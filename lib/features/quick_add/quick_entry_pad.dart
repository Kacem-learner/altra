import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/services/transaction_entry_service.dart';
import '../transactions/category_scroller.dart';
import 'amount_entry.dart';

/// Calculator-style entry: type, amount keypad, quick categories, optional
/// note and Save. Used by the in-app Quick Expense Pad and by lock-screen
/// quick add; both save through [TransactionEntryService].
class QuickEntryPad extends ConsumerStatefulWidget {
  const QuickEntryPad({
    super.key,
    required this.source,
    required this.onSaved,
    this.onManageCategories,
  });

  final EntrySource source;

  /// Called after each successful save.
  final void Function(EntryResult result) onSaved;

  /// Shown in the More sheet when set (in-app only).
  final VoidCallback? onManageCategories;

  /// Quick categories shown before "More".
  static const visibleCategories = CategoryScroller.visibleCount;

  @override
  ConsumerState<QuickEntryPad> createState() => _QuickEntryPadState();
}

class _QuickEntryPadState extends ConsumerState<QuickEntryPad> {
  late TxType _type = ref.read(settingsProvider).defaultTxType;
  String _amount = '';
  int? _categoryId;
  String? _error;
  bool _saving = false;
  final _note = TextEditingController();

  /// Identifies this entry; a new one is made after each successful save, so
  /// a repeated tap or retry of the same entry is never stored twice.
  String _entryKey = newEntryKey();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _press(String key) => setState(() {
        _amount = AmountEntry.press(_amount, key);
        _error = null;
      });

  void _select(int id) => setState(() {
        _categoryId = id;
        _error = null;
      });

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final result = await ref.read(transactionEntryServiceProvider).quickAdd(
            amountText: _amount,
            type: _type,
            categoryId: _categoryId,
            source: widget.source,
            description: _note.text,
            entryKey: _entryKey,
          );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _amount = '';
        _note.clear();
        _error = null;
        _entryKey = newEntryKey();
      });
      widget.onSaved(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is EntryException ? e.message : errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final symbol = ref.watch(currencyProvider).symbol;
    final isIncome = _type == TxType.income;

    return CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  onSelectionChanged: (v) => setState(() {
                    _type = v.first;
                    _categoryId = null;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const SizedBox(width: 64),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: '$symbol ',
                                style: TextStyle(
                                    fontSize: 30, color: p.muted, fontWeight: FontWeight.w600)),
                            TextSpan(
                              text: AmountEntry.display(_amount),
                              style: TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w700,
                                color: _amount.isEmpty
                                    ? p.muted
                                    : (isIncome ? p.income : p.text),
                              ),
                            ),
                          ]),
                          semanticsLabel: 'Amount $symbol${AmountEntry.display(_amount)}',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: TextButton(
                        onPressed: _amount.isEmpty ? null : () => setState(() => _amount = ''),
                        child: const Text('Clear'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CategoryScroller(
                  type: _type,
                  selectedId: _categoryId,
                  onSelected: _select,
                  onManage: widget.onManageCategories,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _note,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Add a note (optional)',
                    prefixIcon: Icon(Icons.notes_rounded),
                    counterText: '',
                    isDense: true,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: 24,
                  child: _error == null
                      ? null
                      : Text(_error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.expense, fontSize: 13)),
                ),
                _Keypad(onKey: _press),
                const SizedBox(height: 10),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isIncome ? 'Save income' : 'Save expense'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});
  final ValueChanged<String> onKey;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['.', '0', AmountEntry.backspace],
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        for (final row in _rows)
          Row(
            children: [
              for (final key in row)
                Expanded(
                  child: SizedBox(
                    height: 58,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onKey(key),
                      child: Center(
                        child: key == AmountEntry.backspace
                            ? Icon(Icons.backspace_outlined,
                                color: p.champagne, semanticLabel: 'Delete')
                            : Text(key,
                                style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w600,
                                    color: p.text)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
