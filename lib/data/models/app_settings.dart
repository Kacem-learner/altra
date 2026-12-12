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
    this.quickEntryEnabled = true,
    this.quickEntryOnLockScreen = true,
    this.defaultTxType = TxType.expense,
    this.quickExpenseCategoryIds = const [],
    this.quickIncomeCategoryIds = const [],
    this.subscriptionReminders = true,
    this.subscriptionReminderHours = const [8, 13, 21],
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

  /// Quick Settings tile, home-screen widget and lock-screen quick add.
  final bool quickEntryEnabled;

  /// When false, quick add asks for the phone's unlock first.
  final bool quickEntryOnLockScreen;

  /// Type the Quick Expense Pad, quick add and widget start with.
  final TxType defaultTxType;

  /// Categories shown first (in this order) in quick entry and the widget.
  /// Empty means automatic: most used first.
  final List<int> quickExpenseCategoryIds;
  final List<int> quickIncomeCategoryIds;

  /// Reminders before subscription due dates.
  final bool subscriptionReminders;

  /// Which reminder times are on (hours: 8 = 8:00 AM, 13 = 1:00 PM,
  /// 21 = 9:00 PM). All three by default.
  final List<int> subscriptionReminderHours;

  List<int> quickCategoryIds(TxType type) =>
      type == TxType.income ? quickIncomeCategoryIds : quickExpenseCategoryIds;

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
    bool? quickEntryEnabled,
    bool? quickEntryOnLockScreen,
    TxType? defaultTxType,
    List<int>? quickExpenseCategoryIds,
    List<int>? quickIncomeCategoryIds,
    bool? subscriptionReminders,
    List<int>? subscriptionReminderHours,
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
      quickEntryEnabled: quickEntryEnabled ?? this.quickEntryEnabled,
      quickEntryOnLockScreen: quickEntryOnLockScreen ?? this.quickEntryOnLockScreen,
      defaultTxType: defaultTxType ?? this.defaultTxType,
      quickExpenseCategoryIds: quickExpenseCategoryIds ?? this.quickExpenseCategoryIds,
      quickIncomeCategoryIds: quickIncomeCategoryIds ?? this.quickIncomeCategoryIds,
      subscriptionReminders: subscriptionReminders ?? this.subscriptionReminders,
      subscriptionReminderHours:
          subscriptionReminderHours ?? this.subscriptionReminderHours,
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
        'quickEntryEnabled': '$quickEntryEnabled',
        'quickEntryOnLockScreen': '$quickEntryOnLockScreen',
        'defaultTxType': defaultTxType.name,
        'quickExpenseCategoryIds': quickExpenseCategoryIds.join(','),
        'quickIncomeCategoryIds': quickIncomeCategoryIds.join(','),
        'subscriptionReminders': '$subscriptionReminders',
        'subscriptionReminderHours': subscriptionReminderHours.join(','),
      };

  factory AppSettings.fromMap(Map<String, String> m) {
    bool b(String k, bool d) => m[k] == null ? d : m[k] == 'true';
    int i(String k, int d) => int.tryParse(m[k] ?? '') ?? d;
    List<int> ids(String k) => [
          for (final part in (m[k] ?? '').split(','))
            if (int.tryParse(part) != null) int.parse(part),
        ];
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
      quickEntryEnabled: b('quickEntryEnabled', true),
      quickEntryOnLockScreen: b('quickEntryOnLockScreen', true),
      defaultTxType: TxType.parse(m['defaultTxType'] ?? 'expense'),
      quickExpenseCategoryIds: ids('quickExpenseCategoryIds'),
      quickIncomeCategoryIds: ids('quickIncomeCategoryIds'),
      subscriptionReminders: b('subscriptionReminders', true),
      subscriptionReminderHours: m['subscriptionReminderHours'] == null
          ? const [8, 13, 21]
          : [
              for (final h in ids('subscriptionReminderHours'))
                if (const [8, 13, 21].contains(h)) h,
            ],
    );
  }
}
