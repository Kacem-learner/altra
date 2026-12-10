import 'package:intl/intl.dart';

/// Exact money helpers. Amounts are always stored as integer minor units
/// (centavos). Floating point is never used for stored values or totals.
class Money {
  Money._();

  /// Largest accepted single amount: 999,999,999.99
  static const int maxCents = 99999999999;

  static final RegExp _pattern = RegExp(r'^(\d{1,9})(?:\.(\d{0,2}))?$');

  /// Parses user input such as "1,250.5" into cents (125050).
  /// Returns null for empty, malformed, or out of range input.
  static int? tryParse(String input) {
    final cleaned = input.replaceAll(',', '').replaceAll(' ', '').trim();
    if (cleaned.isEmpty) return null;
    final m = _pattern.firstMatch(cleaned);
    if (m == null) return null;
    final whole = int.parse(m.group(1)!);
    final fracStr = (m.group(2) ?? '').padRight(2, '0');
    final frac = fracStr.isEmpty ? 0 : int.parse(fracStr);
    final cents = whole * 100 + frac;
    if (cents > maxCents) return null;
    return cents;
  }

  /// Validation message for an amount field, or null when valid.
  static String? validate(String? input, {bool allowZero = false}) {
    final text = (input ?? '').trim();
    if (text.isEmpty) return 'Enter an amount';
    final cents = tryParse(text);
    if (cents == null) {
      final cleaned = text.replaceAll(',', '');
      if (RegExp(r'\.\d{3,}$').hasMatch(cleaned)) {
        return 'Use at most 2 decimal places';
      }
      return 'Enter a valid amount';
    }
    if (!allowZero && cents == 0) return 'Amount must be greater than zero';
    return null;
  }

  static final NumberFormat _grouped = NumberFormat('#,##0', 'en_US');

  /// Formats cents as "1,250.50" (no currency symbol).
  static String plain(int cents, {bool showCents = true}) {
    final negative = cents < 0;
    final abs = cents.abs();
    final whole = _grouped.format(abs ~/ 100);
    final frac = (abs % 100).toString().padLeft(2, '0');
    final body = showCents ? '$whole.$frac' : whole;
    return negative ? '-$body' : body;
  }

  /// Formats cents with a currency symbol, e.g. "₱1,250.50" or "-₱20.00".
  static String format(int cents, String symbol, {bool showCents = true}) {
    final body = plain(cents.abs(), showCents: showCents);
    return cents < 0 ? '-$symbol$body' : '$symbol$body';
  }

  /// Compact label for chart axes, e.g. "1.2k". Display only.
  static String compact(int cents) {
    final v = cents / 100;
    if (v.abs() >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v.abs() >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return v.toStringAsFixed(0);
  }

  /// Text for an edit field from cents, e.g. 125050 -> "1250.50".
  static String toInput(int cents) {
    final whole = cents ~/ 100;
    final frac = cents % 100;
    return frac == 0 ? '$whole' : '$whole.${frac.toString().padLeft(2, '0')}';
  }
}
