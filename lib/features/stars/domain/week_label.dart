// Labels for the voting week (Saturday 00:00 Tehran to the next Saturday).
//
// Persian shows the Solar Hijri calendar with Persian digits
// ("۷ تا ۱۳ آذر"); other languages show Gregorian dates via intl
// ("Nov 28 – Dec 4"). Pure functions, no tz database: Tehran is a fixed
// UTC+03:30.

import 'package:intl/intl.dart';

import '../data/star_models.dart';

/// A Solar Hijri (Jalali) date.
class JalaliDate {
  const JalaliDate(this.year, this.month, this.day);
  final int year;
  final int month;
  final int day;

  /// Gregorian (proleptic) to Jalali; the arithmetic algorithm used by
  /// jalaali-js / jdf, valid for the whole range NOVA can meet.
  factory JalaliDate.fromGregorian(int gy, int gm, int gd) {
    const gDaysBeforeMonth = [
      0,
      31,
      59,
      90,
      120,
      151,
      181,
      212,
      243,
      273,
      304,
      334,
    ];
    final gy2 = gm > 2 ? gy + 1 : gy;
    var days =
        355666 +
        365 * gy +
        (gy2 + 3) ~/ 4 -
        (gy2 + 99) ~/ 100 +
        (gy2 + 399) ~/ 400 +
        gd +
        gDaysBeforeMonth[gm - 1];
    var jy = -1595 + 33 * (days ~/ 12053);
    days %= 12053;
    jy += 4 * (days ~/ 1461);
    days %= 1461;
    if (days > 365) {
      jy += (days - 1) ~/ 365;
      days = (days - 1) % 365;
    }
    if (days < 186) {
      return JalaliDate(jy, 1 + days ~/ 31, 1 + days % 31);
    }
    return JalaliDate(jy, 7 + (days - 186) ~/ 30, 1 + (days - 186) % 30);
  }

  @override
  bool operator ==(Object other) =>
      other is JalaliDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => '$year/$month/$day';
}

const List<String> kJalaliMonthsFa = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

const List<String> _monthsEn = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String toPersianDigits(String s) => s.replaceAllMapped(
  RegExp('[0-9]'),
  (m) => String.fromCharCode(0x06F0 + m[0]!.codeUnitAt(0) - 0x30),
);

/// The Tehran wall-clock calendar day of a UTC instant.
DateTime tehranDay(DateTime instant) {
  final l = instant.toUtc().add(kTehranOffset);
  return DateTime.utc(l.year, l.month, l.day);
}

/// "۷ تا ۱۳ آذر" / "Nov 28 – Dec 4" for the week [weekStart] (inclusive,
/// UTC instant) to [weekEnd] (exclusive). The last day shown is the Friday.
String weekRangeLabel(
  DateTime weekStart,
  DateTime weekEnd,
  String languageCode,
) {
  final first = tehranDay(weekStart);
  final last = tehranDay(weekEnd.subtract(const Duration(minutes: 1)));
  if (languageCode == 'fa') {
    final a = JalaliDate.fromGregorian(first.year, first.month, first.day);
    final b = JalaliDate.fromGregorian(last.year, last.month, last.day);
    final text = a.month == b.month
        ? '${a.day} تا ${b.day} ${kJalaliMonthsFa[b.month - 1]}'
        : '${a.day} ${kJalaliMonthsFa[a.month - 1]} تا '
              '${b.day} ${kJalaliMonthsFa[b.month - 1]}';
    return toPersianDigits(text);
  }
  String fmt(DateTime d) {
    try {
      return DateFormat.MMMd(languageCode).format(d);
    } catch (_) {
      // Locale data not loaded (before the app's localization delegates ran,
      // or in plain unit tests): a fixed English "Nov 28".
      return '${_monthsEn[d.month - 1]} ${d.day}';
    }
  }

  return '${fmt(first)} – ${fmt(last)}';
}

/// Time left until [weekEnd], rounded for display: whole days when at
/// least one day is left, otherwise whole hours (at least 1).
({int days, int hours}) timeLeftInWeek(DateTime weekEnd, DateTime now) {
  final left = weekEnd.toUtc().difference(now.toUtc());
  if (left.isNegative) return (days: 0, hours: 0);
  if (left.inHours >= 24) return (days: left.inDays, hours: 0);
  return (days: 0, hours: left.inHours < 1 ? 1 : left.inHours);
}
