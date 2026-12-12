import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../data/services/launch_route.dart';
import '../data/services/notification_service.dart';
import '../data/services/quick_entry_bridge.dart';
import '../data/services/subscription_reminders.dart';
import '../data/services/subscription_schedule.dart';
import '../data/services/subscription_service.dart';
import '../core/widgets/common.dart';
import '../features/security/lock_gate.dart';
import '../features/settings/reminder_sync.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class AltraApp extends ConsumerStatefulWidget {
  const AltraApp({super.key});

  @override
  ConsumerState<AltraApp> createState() => _AltraAppState();
}

class _AltraAppState extends ConsumerState<AltraApp> with WidgetsBindingObserver {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.onResponse = _onNotification;
    // Re-apply reminder schedules on launch (e.g. after allowance date moves).
    WidgetsBinding.instance.addPostFrameCallback((_) => syncReminders(ref));
    // Keep the home-screen widget and Quick Settings tile up to date.
    QuickEntryBridge.listen(ref);
    // Launcher shortcut or widget "Full entry" while the app is running.
    LaunchRoute.listen((route) {
      if (ref.read(settingsProvider).onboarded) ref.read(routerProvider).push(route);
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    if (NotificationService.onResponse == _onNotification) {
      NotificationService.onResponse = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Subscription reminders follow the data: a new, edited, cancelled or
  /// paid subscription (or a deleted payment) reschedules them shortly after.
  void _scheduleSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(milliseconds: 600), () => syncReminders(ref));
  }

  Future<void> _onNotification(NotificationResponse r) async {
    if (!ref.read(settingsProvider).onboarded) return;
    final payload = ReminderPayload.parse(r.payload);
    if (r.actionId == ReminderActions.paid && payload != null) {
      try {
        final result = await ref.read(subscriptionServiceProvider).recordPayment(
            subscriptionId: payload.subscriptionId, cycleKey: payload.cycleKey);
        await ref.read(notificationServiceProvider).cancelIds(
            SubscriptionSchedule.notificationIdsFor(payload.subscriptionId, result.cycle));
        _messengerKey.currentState?.showSnackBar(SnackBar(
            content: Text(result.message(ref.read(currencyProvider).symbol))));
      } catch (e) {
        _messengerKey.currentState
            ?.showSnackBar(SnackBar(content: Text(errorText(e))));
      }
      return;
    }
    if (r.actionId == ReminderActions.dismiss) return;
    final route = reminderRoute(r.payload);
    if (route != null) ref.read(routerProvider).push(route);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Lock-screen quick add and notification actions write from another
      // isolate or process, which this one's live queries can't see. Re-run
      // them on return, and re-check reminders (time zone or day may have
      // changed).
      final db = ref.read(databaseProvider);
      db.markTablesUpdated([db.txEntries, db.subscriptions, db.subscriptionPayments]);
      ref.read(todayProvider.notifier).refresh();
      _scheduleSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(subscriptionsProvider, (prev, next) {
      if (prev?.value != null) _scheduleSync();
    });
    ref.listen(subscriptionPaymentsProvider, (prev, next) {
      if (prev?.value != null) _scheduleSync();
    });
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'ALTRA',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) => LockGate(child: child ?? const SizedBox()),
    );
  }
}
