import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../providers.dart';

/// Categories shown on the home-screen widget.
const widgetCategoryCount = 4;

/// What Android's quick-entry surfaces (widget, Quick Settings tile) need to
/// know. Never contains balances or transaction details.
final quickEntryConfigProvider = Provider<Map<String, Object?>>((ref) {
  final s = ref.watch(settingsProvider);
  final type = s.defaultTxType;
  return {
    'enabled': s.quickEntryEnabled,
    'onboarded': s.onboarded,
    'lockScreen': s.quickEntryOnLockScreen,
    'type': type.name,
    'symbol': ref.watch(currencyProvider).symbol,
    'categories': [
      for (final c in ref.watch(quickCategoriesProvider(type)).take(widgetCategoryCount))
        {'id': c.id, 'name': c.name},
    ],
  };
});

/// Sends the quick-entry configuration to Android, which stores it for the
/// widget and tile. Repeated identical configurations are not re-sent.
class QuickEntryBridge {
  static const _channel = MethodChannel('altra/quick_entry');
  static String? _lastSent;

  static Future<void> sync(Map<String, Object?> config) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final json = jsonEncode(config);
    if (json == _lastSent) return;
    try {
      await _channel.invokeMethod<void>('sync', json);
      _lastSent = json;
    } on MissingPluginException {
      // Not running inside the Android app (tests).
    } catch (e) {
      debugPrint('Quick entry sync failed: $e');
    }
  }

  /// Keeps Android up to date while the app runs.
  static void listen(WidgetRef ref) {
    ref.listenManual(quickEntryConfigProvider, (_, next) => sync(next),
        fireImmediately: true);
  }
}

/// Request sent by the home-screen widget's Save button.
class WidgetSaveRequest {
  const WidgetSaveRequest({
    required this.amount,
    required this.type,
    required this.categoryId,
    required this.entryKey,
  });

  factory WidgetSaveRequest.fromMap(Map<String, Object?> m) => WidgetSaveRequest(
        amount: '${m['amount'] ?? ''}',
        type: TxType.parse('${m['type'] ?? 'expense'}'),
        categoryId: (m['categoryId'] as num?)?.toInt(),
        entryKey: m['entryKey'] as String?,
      );

  final String amount;
  final TxType type;
  final int? categoryId;
  final String? entryKey;
}
