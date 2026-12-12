import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/repositories/subscription_repository.dart';
import '../../data/services/subscription_schedule.dart';
import 'subscription_widgets.dart';

/// Whether notifications can currently appear (null while unknown).
final notificationsEnabledProvider = FutureProvider.autoDispose<bool?>(
    (ref) => ref.read(notificationServiceProvider).enabled());

/// Active subscriptions with their next payment, and cancelled ones below.
class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final views = ref.watch(subscriptionViewsProvider);
    final remindersOn = ref.watch(settingsProvider.select((s) => s.subscriptionReminders));
    final notificationsOn = ref.watch(notificationsEnabledProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Subscriptions'),
        actions: [
          IconButton(
            tooltip: 'Reminder settings',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/subscriptions/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add subscription'),
      ),
      body: views.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (all) {
          final active = all.where((v) => v.record.active).toList()
            ..sort((a, b) => a.next!.due.compareTo(b.next!.due));
          final cancelled = all.where((v) => !v.record.active).toList();
          final monthly = active.fold<int>(0, (t, v) => t + v.record.amountCents);
          if (all.isEmpty) {
            return const EmptyState(
              icon: Icons.autorenew_rounded,
              title: 'No subscriptions yet',
              message: 'Add Netflix, Spotify, your gym or any monthly payment. ALTRA reminds '
                  'you before each due date, and a payment counts as an expense once you '
                  'mark it as paid.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              if (remindersOn && notificationsOn == false)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AltraCard(
                    onTap: () async {
                      await ref.read(notificationServiceProvider).requestPermission();
                      ref.invalidate(notificationsEnabledProvider);
                    },
                    child: Row(
                      children: [
                        Icon(Icons.notifications_off_outlined, color: p.warning),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Notifications are off for ALTRA, so reminders only show here '
                            'and on Home. Tap to allow them.',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (active.isNotEmpty) ...[
                AltraCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('${active.length} active',
                            style: TextStyle(color: p.muted)),
                      ),
                      Text('${ref.money(monthly)} / month',
                          style: TextStyle(
                              color: p.gold, fontWeight: FontWeight.w700, fontSize: 16)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const SectionHeader('Active'),
                for (final v in active) _SubscriptionTile(view: v),
              ],
              if (cancelled.isNotEmpty) ...[
                const SizedBox(height: 18),
                const SectionHeader('Cancelled'),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Kept with their payment history. Reactivate any time.',
                      style: TextStyle(color: p.muted, fontSize: 13)),
                ),
                for (final v in cancelled) _SubscriptionTile(view: v),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SubscriptionTile extends ConsumerWidget {
  const _SubscriptionTile({required this.view});
  final SubscriptionView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = view.record;
    final cat = ref.watch(categoryMapProvider)[s.categoryId];
    final next = view.next, status = view.status;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AltraCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        onTap: () => context.push('/subscriptions/${s.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryBadge(iconKey: cat?.iconKey ?? 'other', size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(
                        next == null
                            ? 'Cancelled ${s.cancelledAt == null ? '' : Dates.dayYear(s.cancelledAt!)}'
                            : 'Next payment ${Dates.day(next.due)}',
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(ref.money(s.amountCents),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: s.active ? p.text : p.muted)),
              ],
            ),
            if (next != null && status != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Flexible(child: PaymentStatusPill(status: status, cycle: next)),
                  const Spacer(),
                  if (status == PaymentStatus.dueToday ||
                      status == PaymentStatus.overdue ||
                      status == PaymentStatus.dueSoon)
                    TextButton.icon(
                      onPressed: () => recordSubscriptionPayment(context, ref, s, next),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Mark as paid'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
