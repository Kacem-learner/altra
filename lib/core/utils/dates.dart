import 'package:intl/intl.dart';

/// Date helpers. All period math uses calendar dates (local midnight) built
/// with the DateTime(y, m, d) constructor so it is safe across DST changes.
class Dates {
  Dates._();

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime today() => dateOnly(DateTime.now());

  static DateTime addDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);

  /// Adds months, clamping the day to the target month's length
  /// (Jan 31 + 1 month = Feb 28/29).
  static DateTime addMonths(DateTime d, int months) {
    final total = d.year * 12 + (d.month - 1) + months;
    final y = total ~/ 12;
    final m = total % 12 + 1;
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d.day > last ? last : d.day);
  }

  /// Whole calendar days from [from] to [to].
  static int daysBetween(DateTime from, DateTime to) {
    final a = DateTime.utc(from.year, from.month, from.day);
    final b = DateTime.utc(to.year, to.month, to.day);
    return b.difference(a).inDays;
  }

  static DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month, 1);
  static DateTime startOfNextMonth(DateTime d) => DateTime(d.year, d.month + 1, 1);

  /// Weeks start on Monday.
  static DateTime startOfWeek(DateTime d) =>
      addDays(dateOnly(d), -(d.weekday - DateTime.monday));

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool inRange(DateTime t, DateTime start, DateTime endExclusive) =>
      !t.isBefore(start) && t.isBefore(endExclusive);

  static final _day = DateFormat('EEE, MMM d');
  static final _dayYear = DateFormat('MMM d, yyyy');
  static final _short = DateFormat('MMM d');
  static final _month = DateFormat('MMMM yyyy');
  static final _monthShort = DateFormat('MMM');
  static final _time = DateFormat('h:mm a');
  static final _full = DateFormat('EEE, MMM d, yyyy • h:mm a');

  static String day(DateTime d) => _day.format(d);
  static String dayYear(DateTime d) => _dayYear.format(d);
  static String short(DateTime d) => _short.format(d);
  static String month(DateTime d) => _month.format(d);
  static String monthShort(DateTime d) => _monthShort.format(d);
  static String time(DateTime d) => _time.format(d);
  static String full(DateTime d) => _full.format(d);

  /// "Today", "Yesterday" or "Mon, Dec 8".
  static String relativeDay(DateTime d) {
    final diff = daysBetween(dateOnly(d), today());
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (d.year != DateTime.now().year) return dayYear(d);
    return day(d);
  }
}
