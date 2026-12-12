import 'package:intl/intl.dart';

import '../../core/utils/money.dart';

/// Keypad editing rules for the quick-add amount. Kept free of widgets so the
/// rules can be unit tested.
class AmountEntry {
  AmountEntry._();

  static const backspace = 'back';
  static final NumberFormat _grouped = NumberFormat('#,##0', 'en_US');

  /// Returns the text after pressing [key] (a digit, "." or [backspace]).
  /// Keys that would make the amount invalid are ignored.
  static String press(String current, String key) {
    if (key == backspace) {
      return current.isEmpty ? current : current.substring(0, current.length - 1);
    }
    if (key == '.') {
      if (current.contains('.')) return current;
      return current.isEmpty ? '0.' : '$current.';
    }
    if (!RegExp(r'^\d$').hasMatch(key)) return current;
    final next = current == '0' ? key : '$current$key';
    return Money.tryParse(next) == null ? current : next;
  }

  /// The typed amount with thousands separators, e.g. "1250.5" -> "1,250.5".
  static String display(String current) {
    if (current.isEmpty) return '0';
    final parts = current.split('.');
    final whole = _grouped.format(int.parse(parts.first));
    return parts.length > 1 ? '$whole.${parts[1]}' : whole;
  }
}
