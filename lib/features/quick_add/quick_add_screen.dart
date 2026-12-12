import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../app/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/transaction_entry_service.dart';
import 'quick_entry_pad.dart';

void _closeQuickAdd() => SystemNavigator.pop();

/// Root widget for the quick-add entry point, which Android shows from the
/// Quick Settings tile (over the lock screen when allowed).
class QuickAddApp extends ConsumerWidget {
  const QuickAddApp({super.key, this.onClose = _closeQuickAdd});

  /// Closes the quick-add screen (finishes the Android activity).
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp(
      title: 'ALTRA quick add',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: QuickAddScreen(onClose: onClose),
    );
  }
}

/// Add-only entry from outside the app. It deliberately shows no balance,
/// history or budget figures, because it can be opened without unlocking
/// the phone or ALTRA's PIN lock.
class QuickAddScreen extends ConsumerStatefulWidget {
  const QuickAddScreen({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  ConsumerState<QuickAddScreen> createState() => _QuickAddScreenState();
}

class _QuickAddScreenState extends ConsumerState<QuickAddScreen> {
  String? _savedLabel;
  Timer? _closeTimer;

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settings = ref.watch(settingsProvider);
    final symbol = ref.watch(currencyProvider).symbol;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: widget.onClose,
        ),
        title: const Text('Quick add'),
      ),
      body: SafeArea(
        top: false,
        child: !settings.onboarded
            ? _Message(
                icon: Icons.info_outline_rounded,
                text: 'Open ALTRA and finish setting it up first.',
                onClose: widget.onClose,
              )
            : !settings.quickEntryEnabled
                ? _Message(
                    icon: Icons.block_rounded,
                    text: 'Quick entry is turned off. You can turn it on in ALTRA under '
                        'Settings > Quick entry.',
                    onClose: widget.onClose,
                  )
                : _savedLabel != null
                    ? _Message(
                        icon: Icons.check_circle_outline_rounded,
                        text: _savedLabel!,
                        onClose: widget.onClose,
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: QuickEntryPad(
                              source: EntrySource.quickAdd,
                              onSaved: (r) {
                                setState(() => _savedLabel = r.message(symbol));
                                _closeTimer =
                                    Timer(const Duration(milliseconds: 1400), widget.onClose);
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Text(
                                'Quick add only records entries. Open ALTRA to see your balance.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: p.muted, fontSize: 12)),
                          ),
                        ],
                      ),
      ),
    );
  }
}

/// The in-app Quick Expense Pad: stays open after each save so several
/// entries can be recorded in a row.
class QuickPadScreen extends ConsumerWidget {
  const QuickPadScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final symbol = ref.watch(currencyProvider).symbol;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.popOrHome(),
        ),
        title: const Text('Add transaction'),
        actions: [
          TextButton(
            onPressed: () => context.pushReplacement('/tx/new'),
            child: const Text('Full form'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: QuickEntryPad(
          source: EntrySource.pad,
          onManageCategories: () => context.push('/categories'),
          onSaved: (r) {
            final warning = r.budgetWarning;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                duration: Duration(seconds: warning == null ? 2 : 5),
                content: Row(children: [
                  Icon(
                      warning == null
                          ? Icons.check_circle_outline_rounded
                          : Icons.warning_amber_rounded,
                      color: warning == null ? p.gold : p.warning,
                      size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(warning == null
                          ? r.message(symbol)
                          : '${r.message(symbol)}. $warning')),
                ]),
              ));
          },
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.onClose});
  final IconData icon;
  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: p.gold),
            const SizedBox(height: 16),
            Text(text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 24),
            OutlinedButton(onPressed: onClose, child: const Text('Close')),
          ],
        ),
      ),
    );
  }
}
