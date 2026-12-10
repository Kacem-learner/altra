import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/amount_dialog.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/repositories/allowance_repository.dart';
import '../../data/services/allowance_calculator.dart';

/// Asks for the amount received (prefilled with the usual allowance) and
/// records it once for [period].
Future<void> recordAllowance(
    BuildContext context, WidgetRef ref, AllowancePeriod period) async {
  final config = ref.read(settingsProvider).allowance;
  if (config == null) return;
  final catRepo = ref.read(categoryRepositoryProvider);
  final allowanceRepo = ref.read(allowanceRepositoryProvider);
  final cents = await AmountDialog.show(
    context,
    AmountDialog(
      title: "Record allowance",
      message: "For ${Dates.short(period.start)} – ${Dates.short(Dates.addDays(period.end, -1))}. "
          "This adds an income entry to your balance.",
      label: "Amount received",
      symbol: ref.read(currencyProvider).symbol,
      confirmLabel: "Record",
      initialCents: config.amountCents,
    ),
  );
  if (cents == null || !context.mounted) return;
  try {
    final catId = await catRepo.allowanceCategoryId();
    await allowanceRepo.recordReceived(
        period: period, amountCents: cents, allowanceCategoryId: catId);
    if (context.mounted) showMessage(context, 'Allowance recorded');
  } on DuplicateAllowanceException {
    if (context.mounted) {
      showMessage(context, 'Allowance for this period is already recorded.', error: true);
    }
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
  }
}

/// Banner shown when the current period's allowance is not yet recorded.
class AllowancePendingBanner extends ConsumerWidget {
  const AllowancePendingBanner({super.key, required this.period});
  final AllowancePeriod period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final amount = ref.watch(settingsProvider.select((s) => s.allowance?.amountCents ?? 0));
    return AltraCard(
      borderColor: p.gold.withValues(alpha: 0.5),
      color: p.gold.withValues(alpha: 0.07),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Icon(Icons.payments_outlined, color: p.gold),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Received your allowance?',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('${ref.money(amount)} expected for this period',
                    style: TextStyle(color: p.muted, fontSize: 13)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => recordAllowance(context, ref, period),
            child: const Text('Record'),
          ),
        ],
      ),
    );
  }
}
