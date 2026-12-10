import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';

class TransactionDetailScreen extends ConsumerWidget {
  const TransactionDetailScreen({super.key, required this.id});
  final int id;

  Future<void> _delete(BuildContext context, WidgetRef ref, bool linked) async {
    final ok = await confirmAction(
      context,
      title: 'Delete transaction?',
      message: linked
          ? 'This is your recorded allowance. Deleting it also removes the allowance record for that period. This cannot be undone.'
          : 'This permanently removes the transaction and updates your balance. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(transactionRepositoryProvider).delete(id);
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      context.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Transaction deleted')));
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final txs = ref.watch(transactionsProvider);
    final linkedIds = ref.watch(allowanceTxIdsProvider);
    return txs.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorView(e)),
      data: (list) {
        final tx = list.where((t) => t.id == id).firstOrNull;
        if (tx == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Transaction not found',
              message: 'It may have been deleted.',
            ),
          );
        }
        final cat = ref.watch(categoryMapProvider)[tx.categoryId];
        final isIncome = tx.type == 'income';
        final linked = linkedIds.contains(tx.id);
        Widget row(IconData icon, String label, String value) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: p.champagne),
                  const SizedBox(width: 14),
                  SizedBox(
                      width: 110, child: Text(label, style: TextStyle(color: p.muted))),
                  Expanded(
                      child: Text(value,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w500))),
                ],
              ),
            );
        return Scaffold(
          appBar: AppBar(
            title: const Text('Transaction'),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => context.push('/tx/${tx.id}/edit'),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                onPressed: () => _delete(context, ref, linked),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AltraCard(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
                child: Column(
                  children: [
                    CategoryBadge(iconKey: cat?.iconKey ?? 'other', isIncome: isIncome, size: 56),
                    const SizedBox(height: 14),
                    Text(
                      '${isIncome ? '+' : '-'}${ref.money(tx.amountCents)}',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: isIncome ? p.income : p.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(isIncome ? 'Income' : 'Expense', style: TextStyle(color: p.muted)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AltraCard(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                child: Column(
                  children: [
                    row(Icons.category_outlined, 'Category',
                        '${cat?.name ?? 'Unknown'}${cat?.archived == true ? ' (deleted)' : ''}'),
                    const Divider(),
                    row(Icons.event_rounded, 'Date', Dates.full(tx.occurredAt)),
                    const Divider(),
                    row(Icons.payments_outlined, 'Payment label', tx.paymentMethod ?? '—'),
                    const Divider(),
                    row(Icons.notes_rounded, 'Description', tx.description ?? '—'),
                    if (linked) ...[
                      const Divider(),
                      row(Icons.account_balance_wallet_outlined, 'Allowance',
                          'Recorded allowance'),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Added ${Dates.full(tx.createdAt)}'
                '${tx.updatedAt.difference(tx.createdAt).inSeconds > 1 ? '\nEdited ${Dates.full(tx.updatedAt)}' : ''}',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }
}
