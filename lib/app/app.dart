import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../features/security/lock_gate.dart';
import '../features/settings/reminder_sync.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class AltraApp extends ConsumerStatefulWidget {
  const AltraApp({super.key});

  @override
  ConsumerState<AltraApp> createState() => _AltraAppState();
}

class _AltraAppState extends ConsumerState<AltraApp> {
  @override
  void initState() {
    super.initState();
    // Re-apply reminder schedules on launch (e.g. after allowance date moves).
    WidgetsBinding.instance.addPostFrameCallback((_) => syncReminders(ref));
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'ALTRA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) => LockGate(child: child ?? const SizedBox()),
    );
  }
}
