import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/subscription_schedule.dart';
import '../../data/services/subscription_service.dart';

String paymentStatusLabel(PaymentStatus s, BillingCycle c, DateTime now) {
  final days = Dates.daysBetween(Dates.dateOnly(now), c.due);
  return switch (s) {
    PaymentStatus.paid => 'Paid',
    PaymentStatus.dueToday => 'Due today',
    PaymentStatus.overdue => 'Overdue',
    PaymentStatus.dueSoon => days == 1 ? 'Due tomorrow' : 'Due in $days days',
    PaymentStatus.upcoming => 'Upcoming',
    PaymentStatus.notRecorded => 'Not recorded',
  };
}

/// Small coloured label for a payment status.
class PaymentStatusPill extends StatelessWidget {
  const PaymentStatusPill({super.key, required this.status, required this.cycle});
  final PaymentStatus status;
  final BillingCycle cycle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = switch (status) {
      PaymentStatus.paid => p.income,
      PaymentStatus.overdue => p.expense,
      PaymentStatus.dueToday || PaymentStatus.dueSoon => p.gold,
      PaymentStatus.upcoming || PaymentStatus.notRecorded => p.muted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(paymentStatusLabel(status, cycle, DateTime.now()),
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

/// Whether the "Mark as paid" button should be offered for this status.
bool canMarkPaid(PaymentStatus? s) =>
    s != null && s != PaymentStatus.paid;

/// Asks for the amount and payment date (prefilled), then records the
/// payment as an expense. Returns true when a payment was recorded.
Future<bool> recordSubscriptionPayment(
  BuildContext context,
  WidgetRef ref,
  SubscriptionRecord sub,
  BillingCycle cycle,
) async {
  final symbol = ref.read(currencyProvider).symbol;
  final category = ref.read(categoryMapProvider)[sub.categoryId]?.name ?? 'its category';
  final picked = await showDialog<({int cents, DateTime paidOn})>(
    context: context,
    builder: (_) => _RecordPaymentDialog(
      sub: sub,
      cycle: cycle,
      symbol: symbol,
      categoryName: category,
    ),
  );
  if (picked == null || !context.mounted) return false;
  try {
    final result = await ref.read(subscriptionServiceProvider).recordPayment(
          subscriptionId: sub.id,
          cycleKey: cycle.key,
          amountCents: picked.cents,
          paidOn: picked.paidOn,
          withBudgetWarning: true,
        );
    // This cycle's reminders are no longer needed.
    await ref
        .read(notificationServiceProvider)
        .cancelIds(SubscriptionSchedule.notificationIdsFor(sub.id, cycle));
    if (context.mounted) {
      final w = result.budgetWarning;
      showMessage(context, w == null ? result.message(symbol) : '${result.message(symbol)}. $w');
    }
    return !result.duplicate;
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
    return false;
  }
}

class _RecordPaymentDialog extends StatefulWidget {
  const _RecordPaymentDialog({
    required this.sub,
    required this.cycle,
    required this.symbol,
    required this.categoryName,
  });
  final SubscriptionRecord sub;
  final BillingCycle cycle;
  final String symbol;
  final String categoryName;

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: Money.toInput(widget.sub.amountCents));
  late DateTime _paidOn = SubscriptionSchedule.defaultPaidOn(widget.cycle, DateTime.now());

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: Text('Record ${widget.sub.name} payment'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Due ${Dates.dayYear(widget.cycle.due)}. This adds an expense in '
              '${widget.categoryName}.',
              style: TextStyle(color: p.muted),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                labelText: 'Amount paid',
                prefixText: '${widget.symbol} ',
              ),
              validator: (v) => Money.validate(v),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _paidOn,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => _paidOn = d);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.event_rounded, color: p.champagne, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Paid on ${Dates.dayYear(_paidOn)}')),
                    Text('Change', style: TextStyle(color: p.gold, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!(_form.currentState?.validate() ?? false)) return;
            Navigator.pop(context, (cents: Money.tryParse(_amount.text)!, paidOn: _paidOn));
          },
          child: const Text('Record payment'),
        ),
      ],
    );
  }
}
