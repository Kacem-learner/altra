import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/allowance_calculator.dart';
import 'record_allowance.dart';

class AllowanceHistoryScreen extends ConsumerWidget {
  const AllowanceHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(settingsProvider.select((s) => s.allowance));
    final summary = ref.watch(allowanceSummaryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Allowance history')),
      body: summary.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (s) {
          if (config == null || s == null || s.history.isEmpty) {
            return const EmptyState(
              icon: Icons.history_rounded,
              title: 'No history yet',
              message: 'Your allowance periods will be listed here.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: s.history.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, i) =>
                AllowancePeriodRow(summary: s.history[i], carryover: config.carryover),
          );
        },
      ),
    );
  }
}

class AllowancePeriodRow extends ConsumerWidget {
  const AllowancePeriodRow({super.key, required this.summary, required this.carryover});
  final AllowancePeriodSummary summary;
  final bool carryover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = summary;
    final isCurrent = s.period.contains(DateTime.now());
    return InkWell(
      onTap: s.receiptTransactionId != null
          ? () => context.push('/tx/${s.receiptTransactionId}')
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${Dates.short(s.period.start)} – ${Dates.short(Dates.addDays(s.period.end, -1))}'
                    '${isCurrent ? '  (current)' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (s.recorded)
                  Text(ref.money(s.receivedCents),
                      style: TextStyle(color: p.income, fontWeight: FontWeight.w700))
                else if (!isCurrent)
                  TextButton(
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero, minimumSize: const Size(60, 30)),
                    onPressed: () => recordAllowance(context, ref, s.period),
                    child: const Text('Record'),
                  )
                else
                  Text('Not recorded', style: TextStyle(color: p.muted, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                'Spent ${ref.money(s.spentCents)}',
                if (carryover && s.carryInCents > 0) 'Carried in ${ref.money(s.carryInCents)}',
                '${s.remainingCents >= 0 ? 'Left' : 'Over'} ${ref.money(s.remainingCents.abs())}',
              ].join(' · '),
              style: TextStyle(
                  color: s.remainingCents < 0 ? p.expense : p.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
