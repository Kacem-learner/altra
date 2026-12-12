import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'data/models/app_settings.dart';
import 'data/providers.dart';
import 'data/repositories/settings_repository.dart';
import 'data/services/notification_service.dart';
import 'data/services/quick_entry_bridge.dart';
import 'data/services/subscription_reminders.dart';
import 'data/services/transaction_entry_service.dart';
import 'features/quick_add/quick_add_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // "Mark as paid" on a subscription reminder is handled in the background.
  NotificationService.backgroundHandler = subscriptionReminderBackground;
  runApp(await _scope(const AltraApp()));
}

/// Entry point for the lock-screen quick add (QuickAddActivity on Android).
/// It runs in its own process and only ever adds transactions.
@pragma('vm:entry-point')
Future<void> quickAddMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await _scope(const QuickAddApp()));
}

/// Entry point run without UI when the home-screen widget's Save button is
/// pressed. It saves through the same [TransactionEntryService] as the app,
/// then reports the outcome and the refreshed widget configuration.
@pragma('vm:entry-point')
Future<void> widgetSaveMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('altra/widget_save');
  final result = await saveFromWidget(
    () async => await channel.invokeMapMethod<String, Object?>('request') ?? const {},
    AppDatabase.new,
  );
  await channel.invokeMethod<void>('result', result);
}

/// Saves one widget entry. Separated from [widgetSaveMain] for testing.
Future<Map<String, Object?>> saveFromWidget(
  Future<Map<String, Object?>> Function() readRequest,
  AppDatabase Function() openDatabase,
) async {
  AppDatabase? db;
  ProviderContainer? container;
  try {
    final request = WidgetSaveRequest.fromMap(await readRequest());
    db = openDatabase();
    final settings = await SettingsRepository(db).load();
    container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue(settings),
    ]);
    // Riverpod pauses providers nobody listens to; keep these live.
    container.listen(categoriesProvider, (_, _) {});
    container.listen(transactionsProvider, (_, _) {});
    await container.read(categoriesProvider.future);
    final saved = await container.read(transactionEntryServiceProvider).quickAdd(
          amountText: request.amount,
          type: request.type,
          categoryId: request.categoryId,
          source: EntrySource.widget,
          entryKey: request.entryKey,
        );
    await container.read(transactionsProvider.future);
    final symbol = container.read(currencyProvider).symbol;
    return {
      'ok': true,
      'message': saved.duplicate
          ? 'Already saved: ${saved.message(symbol)}'
          : saved.message(symbol),
      'config': container.read(quickEntryConfigProvider),
    };
  } on EntryException catch (e) {
    return {'ok': false, 'message': e.message};
  } catch (e) {
    debugPrint('Widget save failed: $e');
    return {'ok': false, 'message': "Couldn't save. Please try again."};
  } finally {
    container?.dispose();
    await db?.close();
  }
}

Future<Widget> _scope(Widget child) async {
  final db = AppDatabase();
  final AppSettings settings = await SettingsRepository(db).load();
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue(settings),
    ],
    child: child,
  );
}
