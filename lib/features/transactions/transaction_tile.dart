import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';

class TransactionTile extends ConsumerWidget {
  const TransactionTile({super.key, required this.tx, this.showDate = false});
  final TxRecord tx;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final category = ref.watch(categoryMapProvider)[tx.categoryId];
    final isIncome = tx.type == 'income';
    final subtitleParts = [
      if (showDate) Dates.relativeDay(tx.occurredAt) else Dates.time(tx.occurredAt),
      ?tx.paymentMethod,
    ];
    return InkWell(
      onTap: () => context.push('/tx/${tx.id}'),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            CategoryBadge(iconKey: category?.iconKey ?? 'other', isIncome: isIncome),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.description?.isNotEmpty == true
                        ? tx.description!
                        : (category?.name ?? 'Uncategorized'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (tx.description?.isNotEmpty == true) category?.name ?? '',
                      ...subtitleParts,
                    ].where((e) => e.isNotEmpty).join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${isIncome ? '+' : '-'}${ref.money(tx.amountCents)}',
              style: TextStyle(
                color: isIncome ? p.income : p.text,
                fontWeight: FontWeight.w700,
                fontSize: 15,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
