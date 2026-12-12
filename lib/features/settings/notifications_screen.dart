import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import 'reminder_sync.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  Future<bool> _ensurePermission(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(notificationServiceProvider).requestPermission();
    if (!ok && context.mounted) {
      showMessage(context,
          'Notifications are blocked. Allow them for ALTRA in your phone settings.',
          error: true);
    }
    return ok;
  }

  Future<void> _sync(BuildContext context, WidgetRef ref) async {
    if (!await syncReminders(ref) && context.mounted) {
      showMessage(context, "Couldn't schedule the reminder on this device. Please try again.",
          error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final time = TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute);

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('All reminders are optional and are created on this device.',
              style: TextStyle(color: p.muted)),
          const SizedBox(height: 16),
          AltraCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.edit_calendar_outlined),
                  title: const Text('Daily reminder'),
                  subtitle: Text('A nudge to record your spending',
                      style: TextStyle(color: p.muted)),
                  value: s.dailyReminder,
                  onChanged: (v) async {
                    if (v && !await _ensurePermission(context, ref)) return;
                    await controller.update((x) => x.copyWith(dailyReminder: v));
                    if (context.mounted) await _sync(context, ref);
                  },
                ),
                if (s.dailyReminder) ...[
                  const Divider(indent: 56),
                  ListTile(
                    leading: const Icon(Icons.schedule_rounded),
                    title: const Text('Reminder time'),
                    trailing: Text(time.format(context),
                        style: TextStyle(color: p.gold, fontWeight: FontWeight.w600)),
                    onTap: () async {
                      final t = await showTimePicker(context: context, initialTime: time);
                      if (t == null) return;
                      await controller.update(
                          (x) => x.copyWith(reminderHour: t.hour, reminderMinute: t.minute));
                      if (context.mounted) await _sync(context, ref);
                    },
                  ),
                ],
                if (s.isStudent) ...[
                  const Divider(indent: 56),
                  SwitchListTile(
                    secondary: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Allowance day reminder'),
                    subtitle: Text(
                      s.allowance == null
                          ? 'Set up your allowance first'
                          : 'At 8:00 AM on your next allowance date',
                      style: TextStyle(color: p.muted),
                    ),
                    value: s.allowanceReminder && s.allowance != null,
                    onChanged: s.allowance == null
                        ? null
                        : (v) async {
                            if (v && !await _ensurePermission(context, ref)) return;
                            await controller.update((x) => x.copyWith(allowanceReminder: v));
                            if (context.mounted) await _sync(context, ref);
                          },
                  ),
                ],
                const Divider(indent: 56),
                SwitchListTile(
                  secondary: const Icon(Icons.warning_amber_rounded),
                  title: const Text('Budget warnings'),
                  subtitle: Text('Show a warning when an expense nears or passes a budget',
                      style: TextStyle(color: p.muted)),
                  value: s.budgetAlerts,
                  onChanged: (v) => controller.update((x) => x.copyWith(budgetAlerts: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader('Subscription reminders'),
          AltraCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.autorenew_rounded),
                  title: const Text('Remind me before payments'),
                  subtitle: Text(
                      'From 5 days before each due date through the due date, until it is '
                      'marked as paid',
                      style: TextStyle(color: p.muted)),
                  value: s.subscriptionReminders,
                  onChanged: (v) async {
                    if (v && !await _ensurePermission(context, ref)) return;
                    await controller.update((x) => x.copyWith(subscriptionReminders: v));
                    if (context.mounted) await _sync(context, ref);
                  },
                ),
                if (s.subscriptionReminders) ...[
                  const Divider(indent: 56),
                  for (final (hour, label) in const [
                    (8, '8:00 AM'),
                    (13, '1:00 PM'),
                    (21, '9:00 PM'),
                  ])
                    CheckboxListTile(
                      secondary: const Icon(Icons.schedule_rounded),
                      title: Text(label),
                      value: s.subscriptionReminderHours.contains(hour),
                      onChanged: (v) async {
                        final hours = {...s.subscriptionReminderHours};
                        v == true ? hours.add(hour) : hours.remove(hour);
                        if (hours.isEmpty) {
                          showMessage(context,
                              'Keep at least one time, or turn subscription reminders off.',
                              error: true);
                          return;
                        }
                        await controller.update((x) => x.copyWith(
                            subscriptionReminderHours: [
                              for (final h in const [8, 13, 21])
                                if (hours.contains(h)) h,
                            ]));
                        if (context.mounted) await _sync(context, ref);
                      },
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'If notifications are blocked, upcoming payments still show on Home and in '
            'Subscriptions.',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

