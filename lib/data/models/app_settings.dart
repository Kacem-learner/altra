import 'package:material_ui/material_ui.dart';

import 'allowance_config.dart';

enum AppMode { student, personal }

enum TxType {
  income,
  expense;

  static TxType parse(String v) => v == 'income' ? TxType.income : TxType.expense;
}

/// All user preferences and profile data, persisted in the settings table.
@immutable
class AppSettings {
  const AppSettings({
    this.onboarded = false,
    this.mode = AppMode.personal,
    this.currencyCode = 'PHP',
    this.themeMode = ThemeMode.dark,
    this.displayName = '',
    this.avatar,
    this.openingBalanceCents = 0,
    this.dailyReminder = false,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.allowanceReminder = false,
    this.budgetAlerts = true,
    this.lockEnabled = false,
    this.pinHash,
    this.pinSalt,
    this.biometricEnabled = false,
    this.allowance,
  });

  final bool onboarded;
  final AppMode mode;
  final String currencyCode;
  final ThemeMode themeMode;
  final String displayName;

  /// `avatar:INDEX` for a built-in avatar, or `file:PATH` for a photo.
  final String? avatar;
  final int openingBalanceCents;
  final bool dailyReminder;
  final int reminderHour;
  final int reminderMinute;
  final bool allowanceReminder;
  final bool budgetAlerts;
  final bool lockEnabled;
  final String? pinHash;
  final String? pinSalt;
  final bool biometricEnabled;
  final AllowanceConfig? allowance;

  bool get isStudent => mode == AppMode.student;

  static const _unset = Object();

  AppSettings copyWith({
    bool? onboarded,
    AppMode? mode,
    String? currencyCode,
    ThemeMode? themeMode,
    String? displayName,
    Object? avatar = _unset,
    int? openingBalanceCents,
    bool? dailyReminder,
    int? reminderHour,
    int? reminderMinute,
    bool? allowanceReminder,
    bool? budgetAlerts,
    bool? lockEnabled,
    Object? pinHash = _unset,
    Object? pinSalt = _unset,
    bool? biometricEnabled,
    Object? allowance = _unset,
  }) {
    return AppSettings(
      onboarded: onboarded ?? this.onboarded,
      mode: mode ?? this.mode,
      currencyCode: currencyCode ?? this.currencyCode,
      themeMode: themeMode ?? this.themeMode,
      displayName: displayName ?? this.displayName,
      avatar: identical(avatar, _unset) ? this.avatar : avatar as String?,
      openingBalanceCents: openingBalanceCents ?? this.openingBalanceCents,
      dailyReminder: dailyReminder ?? this.dailyReminder,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      allowanceReminder: allowanceReminder ?? this.allowanceReminder,
      budgetAlerts: budgetAlerts ?? this.budgetAlerts,
      lockEnabled: lockEnabled ?? this.lockEnabled,
      pinHash: identical(pinHash, _unset) ? this.pinHash : pinHash as String?,
      pinSalt: identical(pinSalt, _unset) ? this.pinSalt : pinSalt as String?,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      allowance: identical(allowance, _unset)
          ? this.allowance
          : allowance as AllowanceConfig?,
    );
  }

  /// Serializes to key/value pairs for the settings table.
  Map<String, String?> toMap() => {
        'onboarded': '$onboarded',
        'mode': mode.name,
        'currency': currencyCode,
        'theme': themeMode.name,
        'displayName': displayName,
        'avatar': avatar,
        'openingBalanceCents': '$openingBalanceCents',
        'dailyReminder': '$dailyReminder',
        'reminderHour': '$reminderHour',
        'reminderMinute': '$reminderMinute',
        'allowanceReminder': '$allowanceReminder',
        'budgetAlerts': '$budgetAlerts',
        'lockEnabled': '$lockEnabled',
        'pinHash': pinHash,
        'pinSalt': pinSalt,
        'biometricEnabled': '$biometricEnabled',
        'allowance': allowance?.encode(),
      };

  factory AppSettings.fromMap(Map<String, String> m) {
    bool b(String k, bool d) => m[k] == null ? d : m[k] == 'true';
    int i(String k, int d) => int.tryParse(m[k] ?? '') ?? d;
    return AppSettings(
      onboarded: b('onboarded', false),
      mode: m['mode'] == 'student' ? AppMode.student : AppMode.personal,
      currencyCode: m['currency'] ?? 'PHP',
      themeMode: ThemeMode.values.firstWhere((t) => t.name == m['theme'],
          orElse: () => ThemeMode.dark),
      displayName: m['displayName'] ?? '',
      avatar: m['avatar'],
      openingBalanceCents: i('openingBalanceCents', 0),
      dailyReminder: b('dailyReminder', false),
      reminderHour: i('reminderHour', 20).clamp(0, 23),
      reminderMinute: i('reminderMinute', 0).clamp(0, 59),
      allowanceReminder: b('allowanceReminder', false),
      budgetAlerts: b('budgetAlerts', true),
      lockEnabled: b('lockEnabled', false),
      pinHash: m['pinHash'],
      pinSalt: m['pinSalt'],
      biometricEnabled: b('biometricEnabled', false),
      allowance: AllowanceConfig.tryDecode(m['allowance']),
    );
  }
}
