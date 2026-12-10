import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/utils/dates.dart';

enum AllowanceSchedule {
  daily('Daily'),
  weekly('Weekly'),
  biweekly('Every 2 weeks'),
  monthly('Monthly');

  const AllowanceSchedule(this.label);
  final String label;
}

/// Student allowance setup.
///
/// Periods run [startDate, nextDate), then repeat every schedule interval
/// counted from [nextDate].
@immutable
class AllowanceConfig {
  const AllowanceConfig({
    required this.amountCents,
    required this.schedule,
    required this.startDate,
    required this.nextDate,
    this.carryover = false,
  });

  final int amountCents;
  final AllowanceSchedule schedule;
  final DateTime startDate;
  final DateTime nextDate;
  final bool carryover;

  /// Suggested next allowance date for a start date.
  static DateTime defaultNextDate(DateTime start, AllowanceSchedule s) =>
      boundaryAfter(Dates.dateOnly(start), s, 1);

  /// The k-th boundary counted from [anchor] (k may be negative).
  static DateTime boundaryAfter(DateTime anchor, AllowanceSchedule s, int k) {
    switch (s) {
      case AllowanceSchedule.daily:
        return Dates.addDays(anchor, k);
      case AllowanceSchedule.weekly:
        return Dates.addDays(anchor, 7 * k);
      case AllowanceSchedule.biweekly:
        return Dates.addDays(anchor, 14 * k);
      case AllowanceSchedule.monthly:
        return Dates.addMonths(anchor, k);
    }
  }

  AllowanceConfig copyWith({
    int? amountCents,
    AllowanceSchedule? schedule,
    DateTime? startDate,
    DateTime? nextDate,
    bool? carryover,
  }) =>
      AllowanceConfig(
        amountCents: amountCents ?? this.amountCents,
        schedule: schedule ?? this.schedule,
        startDate: startDate ?? this.startDate,
        nextDate: nextDate ?? this.nextDate,
        carryover: carryover ?? this.carryover,
      );

  String encode() => jsonEncode({
        'amountCents': amountCents,
        'schedule': schedule.name,
        'startDate': _d(startDate),
        'nextDate': _d(nextDate),
        'carryover': carryover,
      });

  static String _d(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static AllowanceConfig? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final start = DateTime.parse(m['startDate'] as String);
      final next = DateTime.parse(m['nextDate'] as String);
      final amount = m['amountCents'] as int;
      if (amount <= 0 || !next.isAfter(start)) return null;
      return AllowanceConfig(
        amountCents: amount,
        schedule: AllowanceSchedule.values.firstWhere(
            (s) => s.name == m['schedule'],
            orElse: () => AllowanceSchedule.weekly),
        startDate: Dates.dateOnly(start),
        nextDate: Dates.dateOnly(next),
        carryover: m['carryover'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}
