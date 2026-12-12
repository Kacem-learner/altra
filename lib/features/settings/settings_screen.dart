import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/currencies.dart';
import '../../core/widgets/amount_dialog.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/services/data_transfer_service.dart';
import 'reminder_sync.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseMode() async {
    final current = ref.read(settingsProvider).mode;
    final picked = await showDialog<AppMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Tracking mode'),
        children: [
          RadioGroup<AppMode>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(ctx, v),
            child: const Column(children: [
              RadioListTile(
                value: AppMode.student,
                title: Text('Student Mode'),
                subtitle: Text('Allowance tracking and daily limits'),
              ),
              RadioListTile(
                value: AppMode.personal,
                title: Text('Personal Mode'),
                subtitle: Text('Income, expenses and budgets'),
              ),
            ]),
          ),
        ],
      ),
    );
    if (picked == null || picked == current) return;
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(mode: picked));
    await syncReminders(ref);
    if (mounted) {
      showMessage(context,
          'Switched to ${picked == AppMode.student ? 'Student' : 'Personal'} Mode. Your data is unchanged.');
    }
  }

  Future<void> _chooseCurrency() async {
    final current = ref.read(settingsProvider).currencyCode;
    final p = context.palette;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, controller) => ListView(
          controller: controller,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Changing currency only changes the symbol shown. Amounts are not converted.',
                  style: TextStyle(color: p.muted)),
            ),
            for (final c in currencies)
              ListTile(
                leading: SizedBox(
                    width: 40,
                    child: Text(c.symbol.trim(),
                        style: TextStyle(color: p.gold, fontWeight: FontWeight.w700))),
                title: Text(c.name),
                subtitle: Text(c.code, style: TextStyle(color: p.muted)),
                trailing: c.code == current ? Icon(Icons.check_rounded, color: p.gold) : null,
                onTap: () => Navigator.pop(ctx, c.code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(currencyCode: picked));
    }
  }

  Future<void> _chooseTheme() async {
    final current = ref.read(settingsProvider).themeMode;
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Theme'),
        children: [
          RadioGroup<ThemeMode>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(ctx, v),
            child: const Column(children: [
              RadioListTile(value: ThemeMode.dark, title: Text('Dark (ALTRA classic)')),
              RadioListTile(value: ThemeMode.light, title: Text('Light')),
              RadioListTile(value: ThemeMode.system, title: Text('Match system')),
            ]),
          ),
        ],
      ),
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(themeMode: picked));
    }
  }

  Future<void> _editOpening() async {
    final s = ref.read(settingsProvider);
    final result = await AmountDialog.show(
      context,
      AmountDialog(
        title: "Starting balance",
        message: "The money you had when you started tracking. Your tracked balance is this plus income minus expenses.",
        label: "Amount",
        symbol: ref.read(currencyProvider).symbol,
        confirmLabel: "Save",
        initialCents: s.openingBalanceCents,
        allowEmptyAsZero: true,
        allowNegative: true,
      ),
    );
    if (result != null) {
      await ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(openingBalanceCents: result));
      if (mounted) showMessage(context, "Starting balance updated");
    }
  }

  Future<void> _exportCsv() => _run(() async {
        final service = ref.read(dataTransferServiceProvider);
        if (await service.transactionCount() == 0) {
          if (mounted) showMessage(context, 'There are no transactions to export yet.', error: true);
          return;
        }
        await service.shareCsv(ref.read(settingsProvider).currencyCode);
      });

  Future<void> _backup() => _run(() async {
        await ref.read(dataTransferServiceProvider).shareBackup(ref.read(settingsProvider));
      });

  Future<void> _restore() => _run(() async {
        final files = await FilePicker.pickFiles(dialogTitle: 'Choose an ALTRA backup');
        if (files.isEmpty) return;
        final service = ref.read(dataTransferServiceProvider);
        final Map<String, dynamic> data;
        try {
          data = service.parseBackup(await files.first.xFile.readAsString());
        } on BackupFormatException catch (e) {
          if (mounted) showMessage(context, e.message, error: true);
          return;
        } catch (_) {
          if (mounted) showMessage(context, 'That file could not be read.', error: true);
          return;
        }
        if (!mounted) return;
        final count = (data['transactions'] as List).length;
        final created = DateTime.tryParse('${data['createdAt']}');
        final ok = await confirmAction(
          context,
          title: 'Restore this backup?',
          message:
              'This backup has $count ${count == 1 ? 'transaction' : 'transactions'}'
              '${created == null ? '' : ' and was made on ${created.year}-${created.month.toString().padLeft(2, '0')}-${created.day.toString().padLeft(2, '0')}'}. '
              'It will REPLACE all data currently in ALTRA. This cannot be undone.',
          confirmLabel: 'Replace data',
          destructive: true,
        );
        if (!ok) return;
        try {
          final restored = await service.restore(data, ref.read(settingsProvider));
          await ref.read(settingsProvider.notifier).replace(restored);
          await syncReminders(ref);
          if (mounted) showMessage(context, 'Backup restored');
        } on BackupFormatException catch (e) {
          if (mounted) showMessage(context, e.message, error: true);
        }
      });

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final p = context.palette;
    final currency = ref.watch(currencyProvider);
    Widget tile(IconData icon, String title, {String? subtitle, VoidCallback? onTap}) =>
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle, style: TextStyle(color: p.muted)),
          trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
          onTap: _busy ? null : onTap,
        );
    Widget group(String title, List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
              child: Text(title.toUpperCase(),
                  style: TextStyle(
                      color: p.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
            ),
            AltraCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(indent: 56),
                  children[i],
                ],
              ]),
            ),
          ],
        );
    final themeLabel = switch (s.themeMode) {
      ThemeMode.dark => 'Dark',
      ThemeMode.light => 'Light',
      ThemeMode.system => 'Match system',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              AltraCard(
                onTap: () => context.push('/profile'),
                child: Row(
                  children: [
                    ProfileAvatar(avatar: s.avatar, name: s.displayName, size: 54),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.displayName.isEmpty ? 'Set up your profile' : s.displayName,
                              style: Theme.of(context).textTheme.titleMedium),
                          Text('Name and profile picture', style: TextStyle(color: p.muted)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.muted),
                  ],
                ),
              ),
              group('Preferences', [
                tile(Icons.swap_horiz_rounded, 'Tracking mode',
                    subtitle: s.isStudent ? 'Student Mode' : 'Personal Mode', onTap: _chooseMode),
                tile(Icons.payments_outlined, 'Currency',
                    subtitle: '${currency.name} (${currency.code})', onTap: _chooseCurrency),
                tile(Icons.contrast_rounded, 'Theme', subtitle: themeLabel, onTap: _chooseTheme),
                tile(Icons.account_balance_wallet_outlined, 'Starting balance',
                    subtitle: ref.money(s.openingBalanceCents), onTap: _editOpening),
                tile(Icons.category_outlined, 'Manage categories',
                    onTap: () => context.push('/categories')),
                tile(Icons.autorenew_rounded, 'Subscriptions',
                    subtitle: 'Monthly payments and reminders',
                    onTap: () => context.push('/subscriptions')),
                tile(Icons.bolt_rounded, 'Quick entry',
                    subtitle: s.quickEntryEnabled
                        ? 'Widget, Quick Settings tile and shortcut'
                        : 'Off outside the app',
                    onTap: () => context.push('/quick-entry')),
                if (!s.isStudent)
                  tile(Icons.donut_large_rounded, 'Budgets', onTap: () => context.go('/plan'))
                else
                  tile(Icons.donut_large_rounded, 'Budgets', onTap: () => context.push('/budgets')),
              ]),
              group('Notifications & security', [
                tile(Icons.notifications_outlined, 'Reminders',
                    subtitle: s.dailyReminder || s.allowanceReminder || s.subscriptionReminders
                        ? 'On'
                        : 'Off',
                    onTap: () => context.push('/notifications')),
                tile(Icons.lock_outline_rounded, 'App lock',
                    subtitle: s.lockEnabled ? 'PIN${s.biometricEnabled ? ' + biometrics' : ''}' : 'Off',
                    onTap: () => context.push('/security')),
              ]),
              group('Your data', [
                tile(Icons.table_view_outlined, 'Export transactions (CSV)',
                    subtitle: 'Share or save a spreadsheet file', onTap: _exportCsv),
                tile(Icons.backup_outlined, 'Back up data',
                    subtitle: 'Create a backup file and save it where you like', onTap: _backup),
                tile(Icons.settings_backup_restore_rounded, 'Restore from backup',
                    subtitle: 'Replace current data with a backup file', onTap: _restore),
              ]),
              group('About', [
                tile(Icons.info_outline_rounded, 'About ALTRA', onTap: () => context.push('/about')),
              ]),
            ],
          ),
          if (_busy)
            const Positioned(
                left: 0, right: 0, top: 0, child: LinearProgressIndicator(minHeight: 2)),
        ],
      ),
    );
  }
}
