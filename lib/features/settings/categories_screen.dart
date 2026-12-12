import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/constants/category_icons.dart';
import '../../core/database/app_database.dart';
import '../../core/widgets/common.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  TxType get _type => _tabs.index == 0 ? TxType.expense : TxType.income;

  Future<void> _edit({CategoryRecord? existing}) async {
    final result = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CategorySheet(existing: existing),
    );
    if (result == null || !mounted) return;
    final repo = ref.read(categoryRepositoryProvider);
    try {
      if (existing == null) {
        await repo.add(result.$1, _type, result.$2);
        if (mounted) showMessage(context, 'Category added');
      } else {
        await repo.update(existing, result.$1, result.$2);
        if (mounted) showMessage(context, 'Category updated');
      }
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  Future<void> _delete(CategoryRecord c) async {
    final ok = await confirmAction(
      context,
      title: 'Delete "${c.name}"?',
      message: 'It will no longer appear when adding transactions. Existing transactions keep this category, and any budget for it is removed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(categoryRepositoryProvider).delete(c);
      if (mounted) showMessage(context, 'Category deleted');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isStudent = ref.watch(settingsProvider.select((s) => s.isStudent));
    final all = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: p.gold,
          labelColor: p.gold,
          unselectedLabelColor: p.muted,
          dividerColor: p.border,
          tabs: const [
            Tab(text: 'Expenses'),
            Tab(text: 'Income'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'New category',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: all.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (list) => TabBarView(
          controller: _tabs,
          children: [
            for (final type in [TxType.expense, TxType.income])
              Builder(
                builder: (context) {
                  final shown = list
                      .where(
                        (c) =>
                            c.type == type.name &&
                            !c.archived &&
                            (isStudent || !c.studentOnly),
                      )
                      .toList();
                  return ReorderableListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    buildDefaultDragHandles: false,
                    header: Padding(
                      padding: const EdgeInsets.only(bottom: 10, left: 4),
                      child: Text(
                        'Drag the handle to change the order categories appear in.',
                        style: TextStyle(color: p.muted, fontSize: 12.5),
                      ),
                    ),
                    onReorderItem: (from, to) async {
                      final ids = [for (final c in shown) c.id];
                      ids.insert(to, ids.removeAt(from));
                      try {
                        await ref.read(categoryRepositoryProvider).reorder(ids);
                      } catch (e) {
                        if (context.mounted) {
                          showMessage(context, errorText(e), error: true);
                        }
                      }
                    },
                    children: [
                      for (final (i, c) in shown.indexed)
                        Padding(
                          key: ValueKey(c.id),
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AltraCard(
                            padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
                            child: Row(
                              children: [
                                ReorderableDragStartListener(
                                  index: i,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    child: Icon(
                                      Icons.drag_indicator_rounded,
                                      color: p.muted,
                                      semanticLabel: 'Reorder ${c.name}',
                                    ),
                                  ),
                                ),
                                CategoryBadge(
                                  iconKey: c.iconKey,
                                  isIncome: type == TxType.income,
                                  size: 38,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (c.isDefault)
                                        Text(
                                          c.studentOnly
                                              ? 'Default · Student'
                                              : 'Default',
                                          style: TextStyle(
                                            color: p.muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (c.isDefault)
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Icon(
                                      Icons.lock_outline_rounded,
                                      size: 18,
                                      color: p.muted,
                                    ),
                                  )
                                else ...[
                                  IconButton(
                                    tooltip: 'Rename',
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => _edit(existing: c),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: p.expense,
                                    ),
                                    onPressed: () => _delete(c),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({this.existing});
  final CategoryRecord? existing;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late String _icon = widget.existing?.iconKey ?? 'other';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'New category' : 'Edit category',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              autofocus: true,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter a name' : null,
            ),
            const SizedBox(height: 8),
            Text('Icon', style: TextStyle(color: p.muted)),
            const SizedBox(height: 8),
            SizedBox(
              height: 168,
              child: GridView.count(
                crossAxisCount: 7,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                children: [
                  for (final e in categoryIcons.entries)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _icon = e.key),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: _icon == e.key
                              ? p.gold.withValues(alpha: 0.18)
                              : null,
                          border: Border.all(
                            color: _icon == e.key ? p.gold : p.border,
                          ),
                        ),
                        child: Icon(
                          e.value,
                          size: 20,
                          color: _icon == e.key ? p.gold : p.champagne,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (_form.currentState?.validate() ?? false) {
                  Navigator.pop(context, (_name.text.trim(), _icon));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
