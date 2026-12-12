import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/transaction_entry_service.dart';
import 'category_scroller.dart';

const paymentMethods = ['Cash', 'GCash', 'Maya', 'Bank', 'Card'];

/// The one full transaction-entry screen, used by "Add transaction" in the
/// app, the widget's "Full entry", the Calendar and editing. Laid out as:
/// amount, category (with Manage categories), the scrolling category row,
/// description, then the remaining details (payment label, date), with Save
/// pinned at the bottom. Expense/Income sits in the header because it
/// decides which categories are offered. Only amount and category are
/// required; the date and time default to now.
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen(
      {super.key, this.editId, this.initialType = TxType.expense, this.initialDate});
  final int? editId;
  final TxType initialType;

  /// Day to record on (from the calendar). The time of day is the current time.
  final DateTime? initialDate;

  @override
  ConsumerState<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  late TxType _type = widget.initialType;
  int? _categoryId;
  String? _payment;
  DateTime _when = DateTime.now();
  bool _whenEdited = false;
  bool _saving = false;
  bool _loading = false;

  /// Linked to an allowance record or a subscription payment: the type is
  /// fixed.
  String? _linkedNote;
  String? _categoryError;
  TxRecord? _original;

  /// Identifies this new entry, so a repeated tap never saves it twice.
  final String _entryKey = newEntryKey();

  bool get _isEdit => widget.editId != null;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
    final d = widget.initialDate;
    if (!_isEdit && d != null && !Dates.sameDay(d, DateTime.now())) {
      final now = DateTime.now();
      _when = DateTime(d.year, d.month, d.day, now.hour, now.minute);
      _whenEdited = true;
    }
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final repo = ref.read(transactionRepositoryProvider);
    final tx = await repo.byId(widget.editId!);
    String? note;
    if (tx != null && await repo.isAllowanceEntry(tx.id)) {
      note = 'This entry is linked to your allowance record.';
    } else if (tx != null && await repo.isSubscriptionPayment(tx.id)) {
      note = 'This entry is a recorded subscription payment.';
    }
    if (!mounted) return;
    if (tx == null) {
      showMessage(context, 'This transaction no longer exists', error: true);
      context.popOrHome();
      return;
    }
    setState(() {
      _original = tx;
      _type = TxType.parse(tx.type);
      _amount.text = Money.toInput(tx.amountCents);
      _description.text = tx.description ?? '';
      _categoryId = tx.categoryId;
      _payment = tx.paymentMethod;
      _when = tx.occurredAt;
      _whenEdited = true;
      _linkedNote = note;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (!mounted) return;
    final t = time ?? TimeOfDay.fromDateTime(_when);
    setState(() {
      _when = DateTime(date.year, date.month, date.day, t.hour, t.minute);
      _whenEdited = true;
    });
  }

  void _setType(TxType t) => setState(() {
        _type = t;
        final c = ref.read(categoryMapProvider)[_categoryId];
        if (c != null && c.type != _type.name) _categoryId = null;
      });

  Future<void> _save() async {
    if (_saving) return;
    final validForm = _form.currentState?.validate() ?? false;
    setState(() => _categoryError = _categoryId == null ? 'Choose a category' : null);
    if (!validForm || _categoryId == null) return;

    final cents = Money.tryParse(_amount.text)!;
    final input = TransactionInput(
      amountCents: cents,
      type: _type,
      categoryId: _categoryId!,
      occurredAt: _whenEdited ? _when : DateTime.now(),
      description: _description.text,
      paymentMethod: _payment,
    );
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final symbol = ref.read(currencyProvider).symbol;
    try {
      final entry = ref.read(transactionEntryServiceProvider);
      final String? warning;
      final String done;
      if (_isEdit) {
        warning = await entry.update(widget.editId!, input,
            original: _original, withBudgetWarning: true);
        done = 'Transaction updated';
      } else {
        final r = await entry.add(input, entryKey: _entryKey, withBudgetWarning: true);
        warning = r.budgetWarning;
        done = r.message(symbol);
      }
      if (!mounted) return;
      context.popOrHome();
      final p = context.palette;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: Duration(seconds: warning == null ? 2 : 5),
          content: Row(children: [
            Icon(warning == null ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
                color: warning == null ? p.gold : p.warning, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(warning == null ? done : '$done. $warning')),
          ]),
        ));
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
    final allCats = ref.watch(categoryMapProvider);
    final isIncome = _type == TxType.income;
    final title = Theme.of(context).textTheme.titleMedium;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit transaction' : 'New transaction'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.popOrHome(),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<TxType>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: TxType.expense,
                      label: Text('Expense'),
                      icon: Icon(Icons.arrow_upward_rounded)),
                  ButtonSegment(
                      value: TxType.income,
                      label: Text('Income'),
                      icon: Icon(Icons.arrow_downward_rounded)),
                ],
                selected: {_type},
                onSelectionChanged: _linkedNote != null ? null : (v) => _setType(v.first),
              ),
            ),
          ),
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
                        : Text(_isEdit
                            ? 'Save changes'
                            : (isIncome ? 'Save income' : 'Save expense')),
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
                      if (_linkedNote != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(_linkedNote!,
                              style: TextStyle(color: p.muted, fontSize: 13)),
                        ),
                      // 1. Amount
                      _AmountField(
                        controller: _amount,
                        symbol: symbol,
                        color: isIncome ? p.income : p.text,
                        autofocus: !_isEdit,
                      ),
                      const SizedBox(height: 22),
                      // 2. Category + Manage categories
                      Row(
                        children: [
                          Expanded(child: Text('Category', style: title)),
                          TextButton.icon(
                            onPressed: () => context.push('/categories'),
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: const Text('Manage categories'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      // 3. Scrolling categories
                      CategoryScroller(
                        type: _type,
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
                      // 4. Description
                      TextFormField(
                        controller: _description,
                        maxLength: 80,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description (optional)',
                          hintText: 'e.g. Lunch with classmates',
                          prefixIcon: Icon(Icons.notes_rounded),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // 5. Remaining details
                      Text('Details', style: title),
                      const SizedBox(height: 10),
                      PaymentLabelPicker(
                        value: _payment,
                        onChanged: (v) => setState(() => _payment = v),
                      ),
                      const SizedBox(height: 14),
                      AltraCard(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        onTap: _pickWhen,
                        child: Row(
                          children: [
                            Icon(Icons.event_rounded, color: p.champagne),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _whenEdited ? Dates.full(_when) : 'Now (recorded automatically)',
                              ),
                            ),
                            Text('Change',
                                style: TextStyle(color: p.gold, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Large amount input: decimals allowed, with a Clear button.
class _AmountField extends StatelessWidget {
  const _AmountField({
    required this.controller,
    required this.symbol,
    required this.color,
    required this.autofocus,
  });
  final TextEditingController controller;
  final String symbol;
  final Color color;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      textAlign: TextAlign.center,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: color),
      decoration: InputDecoration(
        labelText: 'Amount',
        hintText: '0.00',
        floatingLabelAlignment: FloatingLabelAlignment.center,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 22),
        prefixText: '$symbol ',
        prefixStyle: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, color: p.muted),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear amount',
                icon: Icon(Icons.cancel_rounded, color: p.muted),
                onPressed: controller.clear,
              ),
      ),
      validator: (v) => Money.validate(v),
    );
  }
}

/// Optional payment label chips (Cash, GCash...). Labels only; ALTRA keeps
/// one tracked balance.
class PaymentLabelPicker extends StatelessWidget {
  const PaymentLabelPicker({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Payment method label', style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in paymentMethods)
              ChoiceChip(
                label: Text(m),
                selected: value == m,
                showCheckmark: false,
                onSelected: (sel) => onChanged(sel ? m : null),
              ),
            if (value != null && !paymentMethods.contains(value))
              ChoiceChip(
                label: Text(value!),
                selected: true,
                onSelected: (_) => onChanged(null),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('Labels are for sorting only. ALTRA keeps one tracked balance.',
            style: TextStyle(color: p.muted, fontSize: 12)),
      ],
    );
  }
}
