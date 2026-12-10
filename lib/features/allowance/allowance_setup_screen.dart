import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/allowance_config.dart';
import '../../data/providers.dart';
import '../settings/reminder_sync.dart';

class AllowanceSetupScreen extends ConsumerStatefulWidget {
  const AllowanceSetupScreen({super.key});

  @override
  ConsumerState<AllowanceSetupScreen> createState() => _AllowanceSetupScreenState();
}

class _AllowanceSetupScreenState extends ConsumerState<AllowanceSetupScreen> {
  final _form = GlobalKey<FormState>();
  late final AllowanceConfig? _existing = ref.read(settingsProvider).allowance;
  late final _amount = TextEditingController(
      text: _existing == null ? '' : Money.toInput(_existing.amountCents));
  late AllowanceSchedule _schedule = _existing?.schedule ?? AllowanceSchedule.weekly;
  late DateTime _start = _existing?.startDate ?? Dates.today();
  late DateTime _next = _existing?.nextDate ??
      AllowanceConfig.defaultNextDate(Dates.today(), AllowanceSchedule.weekly);
  late bool _carryover = _existing?.carryover ?? false;
  String? _dateError;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  DateTime get _maxNext => AllowanceConfig.boundaryAfter(_start, _schedule, 1);

  void _resetNext() => _next = AllowanceConfig.defaultNextDate(_start, _schedule);

  Future<void> _pickStart() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: Dates.addDays(Dates.today(), 365),
      helpText: 'Date of the allowance you are tracking from',
    );
    if (d != null) {
      setState(() {
        _start = Dates.dateOnly(d);
        _resetNext();
        _dateError = null;
      });
    }
  }

  Future<void> _pickNext() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _next,
      firstDate: Dates.addDays(_start, 1),
      lastDate: _maxNext,
      helpText: 'Next allowance date',
    );
    if (d != null) {
      setState(() {
        _next = Dates.dateOnly(d);
        _dateError = null;
      });
    }
  }

  Future<void> _save() async {
    final valid = _form.currentState?.validate() ?? false;
    if (!_next.isAfter(_start) || _next.isAfter(_maxNext)) {
      setState(() => _dateError =
          'Next allowance must be after the start date and within one ${_schedule.label.toLowerCase()} period.');
      return;
    }
    if (!valid) return;
    final config = AllowanceConfig(
      amountCents: Money.tryParse(_amount.text)!,
      schedule: _schedule,
      startDate: _start,
      nextDate: _next,
      carryover: _carryover,
    );
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(allowance: config));
    await syncReminders(ref);
    if (!mounted) return;
    showMessage(context, 'Allowance saved');
    context.pop();
  }

  Future<void> _remove() async {
    final ok = await confirmAction(context,
        title: 'Remove allowance setup?',
        message:
            'Allowance tracking will stop. Your recorded allowance entries stay in your transactions.',
        confirmLabel: 'Remove',
        destructive: true);
    if (!ok) return;
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(allowance: null));
    await syncReminders(ref);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final symbol = ref.watch(currencyProvider).symbol;
    Widget dateTile(String label, DateTime d, VoidCallback onTap, String help) => AltraCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.event_rounded, color: p.champagne),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(color: p.muted, fontSize: 12.5)),
                    const SizedBox(height: 2),
                    Text(Dates.dayYear(d), style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(help, style: TextStyle(color: p.muted, fontSize: 12)),
                  ],
                ),
              ),
              Text('Change', style: TextStyle(color: p.gold, fontWeight: FontWeight.w600)),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(_existing == null ? 'Set up allowance' : 'Edit allowance')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: InputDecoration(
                labelText: 'Allowance amount',
                hintText: '0.00',
                prefixText: '$symbol ',
              ),
              validator: (v) => Money.validate(v),
            ),
            const SizedBox(height: 20),
            Text('How often?', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in AllowanceSchedule.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: _schedule == s,
                    showCheckmark: false,
                    onSelected: (_) => setState(() {
                      _schedule = s;
                      _resetNext();
                      _dateError = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            dateTile('Start date', _start, _pickStart, 'When the current allowance was received'),
            const SizedBox(height: 10),
            dateTile('Next allowance date', _next, _pickNext,
                'Following allowances repeat ${_schedule.label.toLowerCase()} from here'),
            if (_dateError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Text(_dateError!, style: TextStyle(color: p.expense, fontSize: 12.5)),
              ),
            const SizedBox(height: 16),
            AltraCard(
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                title: const Text('Carry over unused allowance'),
                subtitle: Text('Money left at the end of a period is added to the next one.',
                    style: TextStyle(color: p.muted)),
                value: _carryover,
                onChanged: (v) => setState(() => _carryover = v),
              ),
            ),
            const SizedBox(height: 28),
            FilledButton(onPressed: _save, child: const Text('Save allowance')),
            if (_existing != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: _remove,
                style: TextButton.styleFrom(foregroundColor: p.expense),
                child: const Text('Remove allowance setup'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
