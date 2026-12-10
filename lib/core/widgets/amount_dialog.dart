import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../utils/money.dart';

/// Dialog asking for an amount. Owns its controller so it is disposed only
/// after the dialog route has fully closed. Returns cents (negative when
/// [allowNegative] and the debt box is ticked), or null if cancelled.
class AmountDialog extends StatefulWidget {
  const AmountDialog({
    super.key,
    required this.title,
    required this.message,
    required this.label,
    required this.symbol,
    required this.confirmLabel,
    this.initialCents,
    this.allowEmptyAsZero = false,
    this.allowNegative = false,
  });

  final String title;
  final String message;
  final String label;
  final String symbol;
  final String confirmLabel;
  final int? initialCents;
  final bool allowEmptyAsZero;
  final bool allowNegative;

  static Future<int?> show(BuildContext context, AmountDialog dialog) =>
      showDialog<int>(context: context, builder: (_) => dialog);

  @override
  State<AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<AmountDialog> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(
      text: (widget.initialCents ?? 0) == 0 ? '' : Money.toInput(widget.initialCents!.abs()));
  late bool _negative = (widget.initialCents ?? 0) < 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    final text = _controller.text.trim();
    final cents = text.isEmpty ? 0 : Money.tryParse(text)!;
    Navigator.pop(context, _negative ? -cents : cents);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message, style: TextStyle(color: p.muted, height: 1.4)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: InputDecoration(
                labelText: widget.label,
                hintText: '0.00',
                prefixText: '${_negative ? '-' : ''}${widget.symbol} ',
              ),
              validator: (v) => widget.allowEmptyAsZero && (v ?? '').trim().isEmpty
                  ? null
                  : Money.validate(v, allowZero: widget.allowEmptyAsZero),
              onFieldSubmitted: (_) => _submit(),
            ),
            if (widget.allowNegative)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _negative,
                onChanged: (v) => setState(() => _negative = v ?? false),
                title: const Text('I started in debt (negative)'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: p.text),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
