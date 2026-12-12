import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/repositories/subscription_repository.dart';
import '../../data/services/subscription_schedule.dart';
import '../settings/reminder_sync.dart';
import '../transactions/category_scroller.dart';
import '../transactions/transaction_form_screen.dart' show PaymentLabelPicker;

/// Add or edit a subscription. Laid out like the transaction form.
class SubscriptionFormScreen extends ConsumerStatefulWidget {
  const SubscriptionFormScreen({super.key, this.editId});
  final int? editId;

  @override
  ConsumerState<SubscriptionFormScreen> createState() => _SubscriptionFormScreenState();
}

class _SubscriptionFormScreenState extends ConsumerState<SubscriptionFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  int? _categoryId;
  String? _payment;
  DateTime? _due;
  bool _active = true;
  bool _wasActive = true;
  bool _saving = false;
  bool _loading = false;
  String? _categoryError;
  String? _dueError;

  bool get _isEdit => widget.editId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final s = await ref.read(subscriptionRepositoryProvider).byId(widget.editId!);
    if (!mounted) return;
    if (s == null) {
      showMessage(context, 'This subscription no longer exists', error: true);
      context.popOrHome();
      return;
    }
    // Editing shows the next due date (not the original start), which is
    // the date people think in.
    final next = SubscriptionSchedule.nextPayment(
        s.plan, ref.read(paidCyclesProvider)[s.id] ?? const {}, DateTime.now());
    setState(() {
      _name.text = s.name;
      _amount.text = Money.toInput(s.amountCents);
      _description.text = s.description ?? '';
      _categoryId = s.categoryId;
      _payment = s.paymentMethod;
      _due = next?.due ?? s.startDate;
      _active = _wasActive = s.active;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      helpText: 'Next payment date',
      initialDate: _due ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (d != null) {
      setState(() {
        _due = d;
        _dueError = null;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final valid = _form.currentState?.validate() ?? false;
    setState(() {
      _categoryError = _categoryId == null ? 'Choose a category' : null;
      _dueError = _due == null ? 'Choose the next payment date' : null;
    });
    if (!valid || _categoryId == null || _due == null) return;
    setState(() => _saving = true);
    final repo = ref.read(subscriptionRepositoryProvider);
    final input = SubscriptionInput(
      name: _name.text,
      amountCents: Money.tryParse(_amount.text)!,
      categoryId: _categoryId!,
      startDate: _due!,
      description: _description.text,
      paymentMethod: _payment,
    );
    try {
      if (_isEdit) {
        await repo.update(widget.editId!, input);
        if (_active != _wasActive) await repo.setCancelled(widget.editId!, !_active);
      } else {
        await repo.add(input);
      }
      // The first subscription with reminders on: ask for the notification
      // permission. If refused, payments still show inside ALTRA.
      var note = '';
      if (ref.read(settingsProvider).subscriptionReminders) {
        final allowed = await ref.read(notificationServiceProvider).requestPermission();
        if (!allowed) note = ' Notifications are off, so reminders will show inside ALTRA.';
      }
      if (mounted) await syncReminders(ref);
      if (!mounted) return;
      context.popOrHome();
      showMessage(context, '${_isEdit ? 'Subscription updated' : 'Subscription added'}.$note');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, errorText(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final symbol = ref.watch(currencyProvider).symbol;
    final title = Theme.of(context).textTheme.titleMedium;
    final allCats = ref.watch(categoryMapProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit subscription' : 'New subscription'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.popOrHome(),
        ),
      ),
      bottomNavigationBar: _loading
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  height: 56,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_isEdit ? 'Save changes' : 'Save subscription'),
                  ),
                ),
              ),
            ),
      body: _loading
          ? const LoadingView()
          : Form(
              key: _form,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      TextFormField(
                        controller: _name,
                        autofocus: !_isEdit,
                        maxLength: 60,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Subscription name',
                          hintText: 'e.g. Netflix',
                          prefixIcon: Icon(Icons.autorenew_rounded),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                          labelText: 'Amount each month',
                          hintText: '0.00',
                          prefixText: '$symbol ',
                          prefixStyle: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w600, color: p.muted),
                        ),
                        validator: (v) => Money.validate(v),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(child: Text('Expense category', style: title)),
                          TextButton.icon(
                            onPressed: () => context.push('/categories'),
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: const Text('Manage categories'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      CategoryScroller(
                        type: TxType.expense,
                        selectedId: _categoryId,
                        extra: allCats[_categoryId],
                        onManage: () => context.push('/categories'),
                        onSelected: (id) => setState(() {
                          _categoryId = id;
                          _categoryError = null;
                        }),
                      ),
                      if (_categoryError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, left: 4),
                          child: Text(_categoryError!,
                              style: TextStyle(color: p.expense, fontSize: 12.5)),
                        ),
                      const SizedBox(height: 22),
                      AltraCard(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        onTap: _pickDue,
                        child: Row(
                          children: [
                            Icon(Icons.event_repeat_rounded, color: p.champagne),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_due == null
                                      ? 'Next payment date'
                                      : 'Next payment ${Dates.dayYear(_due!)}'),
                                  if (_due != null)
                                    Text(
                                      'Repeats monthly on day ${_due!.day}'
                                      '${_due!.day > 28 ? ' (last day in shorter months)' : ''}',
                                      style: TextStyle(color: p.muted, fontSize: 12.5),
                                    ),
                                ],
                              ),
                            ),
                            Text(_due == null ? 'Choose' : 'Change',
                                style: TextStyle(color: p.gold, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      if (_dueError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, left: 4),
                          child: Text(_dueError!,
                              style: TextStyle(color: p.expense, fontSize: 12.5)),
                        ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _description,
                        maxLength: 80,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description (optional)',
                          hintText: 'e.g. Family plan',
                          prefixIcon: Icon(Icons.notes_rounded),
                        ),
                      ),
                      const SizedBox(height: 10),
                      PaymentLabelPicker(
                        value: _payment,
                        onChanged: (v) => setState(() => _payment = v),
                      ),
                      if (_isEdit) ...[
                        const SizedBox(height: 14),
                        AltraCard(
                          padding: EdgeInsets.zero,
                          child: SwitchListTile(
                            title: const Text('Active'),
                            subtitle: Text(
                              _active
                                  ? 'Repeats every month with reminders'
                                  : 'Cancelled: no more due dates or reminders',
                              style: TextStyle(color: p.muted),
                            ),
                            value: _active,
                            onChanged: (v) => setState(() => _active = v),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Nothing is counted as spent until you mark a payment as paid. '
                        'Each payment is saved as a normal expense.',
                        style: TextStyle(color: p.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
