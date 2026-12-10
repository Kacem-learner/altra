import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/budget_calculator.dart';

const paymentMethods = ['Cash', 'GCash', 'Maya', 'Bank', 'Card'];

/// Add or edit a transaction. Only amount, type and category are required;
/// the date and time default to now.
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key, this.editId, this.initialType = TxType.expense});
  final int? editId;
  final TxType initialType;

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
  bool _linkedAllowance = false;
  String? _categoryError;
  TxRecord? _original;

  bool get _isEdit => widget.editId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final repo = ref.read(transactionRepositoryProvider);
    final tx = await repo.byId(widget.editId!);
    final linked = tx == null ? false : await repo.isAllowanceEntry(tx.id);
    if (!mounted) return;
    if (tx == null) {
      showMessage(context, 'This transaction no longer exists', error: true);
      context.pop();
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
      _linkedAllowance = linked;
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

  Future<void> _save() async {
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
    final warning = _budgetWarning(input);
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(transactionRepositoryProvider);
      if (_isEdit) {
        await repo.update(widget.editId!, input);
      } else {
        await repo.add(input);
      }
      if (!mounted) return;
      context.pop();
      final p = context.palette;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: Duration(seconds: warning == null ? 2 : 5),
          content: Row(children: [
            Icon(warning == null ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
                color: warning == null ? p.gold : p.warning, size: 20),
            const SizedBox(width: 10),
            Expanded(
                child: Text(warning ?? (_isEdit ? 'Transaction updated' : 'Transaction saved'))),
          ]),
        ));
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, errorText(e), error: true);
      }
    }
  }

  /// Message if saving this expense crosses 80% or 100% of a budget.
  String? _budgetWarning(TransactionInput input) {
    if (input.type != TxType.expense) return null;
    if (!ref.read(settingsProvider).budgetAlerts) return null;
    final now = DateTime.now();
    if (!Dates.inRange(input.occurredAt, Dates.startOfMonth(now), Dates.startOfNextMonth(now))) {
      return null;
    }
    final statuses = ref.read(budgetStatusesProvider).value ?? const <BudgetStatus>[];
    final o = _original;
    final cats = ref.read(categoryMapProvider);
    for (final s in statuses) {
      final applies = s.isTotal || s.budget.categoryId == input.categoryId;
      if (!applies) continue;
      var before = s.spentCents;
      // When editing, remove the original amount if it counted here.
      if (o != null &&
          o.type == 'expense' &&
          Dates.inRange(o.occurredAt, Dates.startOfMonth(now), Dates.startOfNextMonth(now)) &&
          (s.isTotal || s.budget.categoryId == o.categoryId)) {
        before -= o.amountCents;
      }
      final after = before + input.amountCents;
      final limit = s.budget.limitCents;
      final name = s.isTotal ? 'monthly budget' : '${cats[s.budget.categoryId]?.name ?? ''} budget';
      if (after > limit && before <= limit) return 'Heads up: you have exceeded your $name.';
      if (after * 100 >= limit * 80 && before * 100 < limit * 80) {
        return 'Heads up: you have used ${(after * 100 ~/ limit)}% of your $name.';
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final symbol = ref.watch(currencyProvider).symbol;
    final categories = ref.watch(selectableCategoriesProvider(_type));
    final allCats = ref.watch(categoryMapProvider);
    // Keep an archived/hidden category visible when editing a record that uses it.
    final shown = [
      ...categories,
      if (_categoryId != null &&
          !categories.any((c) => c.id == _categoryId) &&
          allCats[_categoryId]?.type == _type.name)
        allCats[_categoryId]!,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit transaction' : 'New transaction'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: _loading
          ? const LoadingView()
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  SegmentedButton<TxType>(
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
                    onSelectionChanged: _linkedAllowance
                        ? null
                        : (v) => setState(() {
                              _type = v.first;
                              final c = allCats[_categoryId];
                              if (c != null && c.type != _type.name) _categoryId = null;
                            }),
                  ),
                  if (_linkedAllowance)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('This entry is linked to your allowance record.',
                          style: TextStyle(color: p.muted, fontSize: 13)),
                    ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _amount,
                    autofocus: !_isEdit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: _type == TxType.income ? p.income : p.text,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Amount',
                      hintText: '0.00',
                      prefixText: '$symbol ',
                      prefixStyle: TextStyle(
                          fontSize: 28, fontWeight: FontWeight.w600, color: p.muted),
                    ),
                    validator: (v) => Money.validate(v),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Text('Category', style: Theme.of(context).textTheme.titleMedium),
                      const Spacer(),
                      TextButton(
                        onPressed: () => context.push('/categories'),
                        child: const Text('Manage'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in shown)
                        ChoiceChip(
                          avatar: Icon(iconForKey(c.iconKey),
                              size: 18, color: _categoryId == c.id ? p.gold : p.champagne),
                          label: Text(c.name),
                          selected: _categoryId == c.id,
                          showCheckmark: false,
                          onSelected: (_) => setState(() {
                            _categoryId = c.id;
                            _categoryError = null;
                          }),
                        ),
                    ],
                  ),
                  if (_categoryError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 4),
                      child: Text(_categoryError!,
                          style: TextStyle(color: p.expense, fontSize: 12.5)),
                    ),
                  const SizedBox(height: 22),
                  Text('Details (optional)', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _description,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'e.g. Lunch with classmates',
                      prefixIcon: Icon(Icons.notes_rounded),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Payment method label', style: TextStyle(color: p.muted, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in paymentMethods)
                        ChoiceChip(
                          label: Text(m),
                          selected: _payment == m,
                          showCheckmark: false,
                          onSelected: (sel) => setState(() => _payment = sel ? m : null),
                        ),
                      if (_payment != null && !paymentMethods.contains(_payment))
                        ChoiceChip(
                          label: Text(_payment!),
                          selected: true,
                          onSelected: (_) => setState(() => _payment = null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('Labels are for sorting only. ALTRA keeps one tracked balance.',
                      style: TextStyle(color: p.muted, fontSize: 12)),
                  const SizedBox(height: 18),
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
                        Text('Change', style: TextStyle(color: p.gold, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_isEdit ? 'Save changes' : 'Save'),
                  ),
                ],
              ),
            ),
    );
  }
}
