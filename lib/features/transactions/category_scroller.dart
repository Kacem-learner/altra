import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';

/// One horizontally scrolling row of category chips in quick-entry order
/// (the person's chosen categories first, then the most used), followed by
/// "More" for the full list. Shared by the transaction form, the Quick
/// Expense Pad and the subscription form so they all look and order alike.
class CategoryScroller extends ConsumerWidget {
  const CategoryScroller({
    super.key,
    required this.type,
    required this.selectedId,
    required this.onSelected,
    this.onManage,
    this.extra,
  });

  final TxType type;
  final int? selectedId;
  final ValueChanged<int> onSelected;

  /// Opens category management from the More sheet (null hides it, e.g. on
  /// the lock screen).
  final VoidCallback? onManage;

  /// A category to keep visible even if it is no longer offered (an archived
  /// category on a record being edited).
  final CategoryRecord? extra;

  /// Chips shown before "More".
  static const visibleCount = 8;

  Future<void> _more(BuildContext context, List<CategoryRecord> all) async {
    final p = context.palette;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(type == TxType.income ? 'Income categories' : 'Expense categories',
                  style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in all)
                        ChoiceChip(
                          avatar: Icon(iconForKey(c.iconKey),
                              size: 18, color: selectedId == c.id ? p.gold : p.champagne),
                          label: Text(c.name),
                          selected: selectedId == c.id,
                          showCheckmark: false,
                          onSelected: (_) => Navigator.pop(ctx, c.id),
                        ),
                    ],
                  ),
                ),
              ),
              if (onManage != null) ...[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onManage!();
                  },
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Manage categories'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (picked != null) onSelected(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final loading = ref.watch(categoriesProvider).isLoading;
    final offered = ref.watch(quickCategoriesProvider(type));
    final x = extra;
    final all = [
      ...offered,
      if (x != null && x.type == type.name && !offered.any((c) => c.id == x.id)) x,
    ];
    var visible = all.take(visibleCount).toList();
    final chosen = all.where((c) => c.id == selectedId).firstOrNull;
    // A category picked from "More" moves to the front so it stays visible.
    if (chosen != null && !visible.contains(chosen)) visible = [chosen, ...visible];

    return SizedBox(
      height: 44,
      child: loading
          ? const Center(
              child: SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
          : ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in visible)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(iconForKey(c.iconKey),
                          size: 18, color: selectedId == c.id ? p.gold : p.champagne),
                      label: Text(c.name),
                      selected: selectedId == c.id,
                      showCheckmark: false,
                      onSelected: (_) => onSelected(c.id),
                    ),
                  ),
                ActionChip(
                  avatar: Icon(Icons.apps_rounded, size: 18, color: p.gold),
                  label: const Text('More'),
                  onPressed: () => _more(context, all),
                ),
              ],
            ),
    );
  }
}
