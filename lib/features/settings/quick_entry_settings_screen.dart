import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import '../../data/services/quick_entry_bridge.dart';
import '../quick_add/quick_entry_pad.dart';

/// Settings for the Quick Expense Pad, home-screen widget, Quick Settings
/// tile and launcher shortcut. Everything has a sensible default.
class QuickEntrySettingsScreen extends ConsumerStatefulWidget {
  const QuickEntrySettingsScreen({super.key});

  @override
  ConsumerState<QuickEntrySettingsScreen> createState() => _QuickEntrySettingsScreenState();
}

class _QuickEntrySettingsScreenState extends ConsumerState<QuickEntrySettingsScreen> {
  TxType _categoryType = TxType.expense;

  Future<void> _update(AppSettings Function(AppSettings s) change) async {
    try {
      await ref.read(settingsProvider.notifier).update(change);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  Future<void> _setPinned(List<int> ids) => _update((s) => _categoryType == TxType.income
      ? s.copyWith(quickIncomeCategoryIds: ids)
      : s.copyWith(quickExpenseCategoryIds: ids));

  Future<void> _choose(List<int> pinned) async {
    final all = ref.read(selectableCategoriesProvider(_categoryType));
    final picked = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ChooseSheet(all: all, initial: pinned),
    );
    if (picked != null) await _setPinned(picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = ref.watch(settingsProvider);
    final cats = ref.watch(categoryMapProvider);
    final pinned = [
      for (final id in s.quickCategoryIds(_categoryType))
        if (cats[id] != null && !cats[id]!.archived) id,
    ];
    final order = ref.watch(quickCategoriesProvider(_categoryType));

    return Scaffold(
      appBar: AppBar(title: const Text('Quick entry')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AltraCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Quick entry outside the app'),
                  subtitle: Text('Home-screen widget and Quick Settings tile',
                      style: TextStyle(color: p.muted)),
                  value: s.quickEntryEnabled,
                  onChanged: (v) => _update((s) => s.copyWith(quickEntryEnabled: v)),
                ),
                SwitchListTile(
                  title: const Text('Allow on the lock screen'),
                  subtitle: Text(
                      s.quickEntryOnLockScreen
                          ? 'The Quick Settings tile opens quick add without unlocking. It never shows balances.'
                          : 'The phone asks you to unlock before quick add opens.',
                      style: TextStyle(color: p.muted)),
                  value: s.quickEntryOnLockScreen,
                  onChanged: s.quickEntryEnabled
                      ? (v) => _update((s) => s.copyWith(quickEntryOnLockScreen: v))
                      : null,
                ),
              ],
            ),
          ),
          const SectionHeader('Start with'),
          SegmentedButton<TxType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TxType.expense, label: Text('Expense')),
              ButtonSegment(value: TxType.income, label: Text('Income')),
            ],
            selected: {s.defaultTxType},
            onSelectionChanged: (v) => _update((s) => s.copyWith(defaultTxType: v.first)),
          ),
          const SizedBox(height: 6),
          Text('The Quick Expense Pad, quick add and the widget start with this type.',
              style: TextStyle(color: p.muted, fontSize: 12.5)),
          const SectionHeader('Quick categories'),
          SegmentedButton<TxType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TxType.expense, label: Text('Expense')),
              ButtonSegment(value: TxType.income, label: Text('Income')),
            ],
            selected: {_categoryType},
            onSelectionChanged: (v) => setState(() => _categoryType = v.first),
          ),
          const SizedBox(height: 10),
          Text(
            'The first ${QuickEntryPad.visibleCategories} appear on the Quick Expense Pad'
            '${_categoryType == s.defaultTxType ? ' and the first $widgetCategoryCount on the widget' : ''}. '
            '${pinned.isEmpty ? 'Now automatic: most used first.' : 'Your choices come first, then the most used.'}',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          if (pinned.isNotEmpty)
            AltraCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) {
                  final ids = [...pinned];
                  ids.insert(to, ids.removeAt(from));
                  _setPinned(ids);
                },
                children: [
                  for (final (i, id) in pinned.indexed)
                    ListTile(
                      key: ValueKey(id),
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: Icon(Icons.drag_indicator_rounded,
                            color: p.muted, semanticLabel: 'Reorder ${cats[id]!.name}'),
                      ),
                      title: Text(cats[id]!.name),
                      trailing: IconButton(
                        tooltip: 'Remove ${cats[id]!.name}',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _setPinned([...pinned]..remove(id)),
                      ),
                    ),
                ],
              ),
            )
          else
            AltraCard(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in order.take(QuickEntryPad.visibleCategories))
                    Chip(
                      avatar: Icon(iconForKey(c.iconKey), size: 16, color: p.champagne),
                      label: Text(c.name),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _choose(pinned),
                  icon: const Icon(Icons.checklist_rounded),
                  label: Text(pinned.isEmpty ? 'Choose categories' : 'Change'),
                ),
              ),
              if (pinned.isNotEmpty) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _setPinned(const []),
                  child: const Text('Use automatic'),
                ),
              ],
            ],
          ),
          TextButton.icon(
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.tune_rounded),
            label: const Text('Add, rename or reorder categories'),
          ),
          const SectionHeader('Where to find it'),
          AltraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HowTo(
                  icon: Icons.widgets_outlined,
                  title: 'Home-screen widget',
                  text: 'Touch and hold your home screen, choose Widgets, then ALTRA. '
                      'Type an amount, pick a category and tap Save.',
                ),
                _HowTo(
                  icon: Icons.add_circle_outline_rounded,
                  title: 'Quick Settings tile',
                  text: 'Swipe down twice, tap the pencil and drag "Quick add" into your tiles. '
                      'It also works from the lock screen when allowed above.',
                ),
                _HowTo(
                  icon: Icons.touch_app_outlined,
                  title: 'App shortcut',
                  text: 'Touch and hold the ALTRA icon and choose Add expense.',
                ),
                Text(
                  'Android phones do not support third-party widgets on the lock screen, '
                  'so the Quick Settings tile is how to add entries while the phone is locked. '
                  'Quick entry never shows your balance or history.',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HowTo extends StatelessWidget {
  const _HowTo({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: p.gold, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(color: p.muted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChooseSheet extends StatefulWidget {
  const _ChooseSheet({required this.all, required this.initial});
  final List<CategoryRecord> all;
  final List<int> initial;

  @override
  State<_ChooseSheet> createState() => _ChooseSheetState();
}

class _ChooseSheetState extends State<_ChooseSheet> {
  late final List<int> _picked = [...widget.initial];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Choose quick categories',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('They appear in the order you tick them.',
                  style: TextStyle(color: p.muted, fontSize: 13)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in widget.all)
                    CheckboxListTile(
                      value: _picked.contains(c.id),
                      secondary: Icon(iconForKey(c.iconKey), color: p.champagne),
                      title: Text(c.name),
                      subtitle: _picked.contains(c.id)
                          ? Text('#${_picked.indexOf(c.id) + 1}',
                              style: TextStyle(color: p.gold))
                          : null,
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _picked.add(c.id);
                        } else {
                          _picked.remove(c.id);
                        }
                      }),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton(
                onPressed: () => Navigator.pop(context, _picked),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
