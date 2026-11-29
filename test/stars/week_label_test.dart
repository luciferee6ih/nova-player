// Voting week boundaries (Saturday 00:00 Tehran) and their labels.
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/domain/week_label.dart';

void main() {
  group('tehranWeekStart', () {
    test('Sunday evening Tehran belongs to the week of the day before', () {
      // 2026-11-29 22:51 Tehran = 19:21 UTC.
      expect(
        tehranWeekStart(DateTime.utc(2026, 11, 29, 19, 21)),
        DateTime.utc(2026, 11, 27, 20, 30),
      );
    });

    test('flips exactly at Saturday 00:00 Tehran (Friday 20:30 UTC)', () {
      expect(
        tehranWeekStart(DateTime.utc(2026, 12, 4, 20, 29, 59)),
        DateTime.utc(2026, 11, 27, 20, 30),
      );
      expect(
        tehranWeekStart(DateTime.utc(2026, 12, 4, 20, 30)),
        DateTime.utc(2026, 12, 4, 20, 30),
      );
    });

    test('Friday late UTC is already Saturday in Tehran', () {
      expect(
        tehranWeekStart(DateTime.utc(2026, 12, 4, 23, 0)),
        DateTime.utc(2026, 12, 4, 20, 30),
      );
    });
  });

  group('JalaliDate', () {
    test('converts known dates', () {
      expect(
        JalaliDate.fromGregorian(2026, 11, 28),
        const JalaliDate(1405, 9, 7),
      );
      expect(
        JalaliDate.fromGregorian(2026, 3, 21),
        const JalaliDate(1405, 1, 1),
      );
      // 1403 is a leap year: 30 Esfand exists.
      expect(
        JalaliDate.fromGregorian(2025, 3, 20),
        const JalaliDate(1403, 12, 30),
      );
    });
  });

  group('weekRangeLabel', () {
    final start = DateTime.utc(2026, 11, 27, 20, 30);
    final end = DateTime.utc(2026, 12, 4, 20, 30);

    test('English shows Saturday to Friday', () {
      expect(weekRangeLabel(start, end, 'en'), 'Nov 28 – Dec 4');
    });

    test('Persian shows Solar Hijri dates with Persian digits', () {
      expect(weekRangeLabel(start, end, 'fa'), '۷ تا ۱۳ آذر');
    });

    test('Persian spanning two months names both', () {
      // Saturday 2026-12-19 = 28 Azar; Friday 2026-12-25 = 4 Dey.
      final s = DateTime.utc(2026, 12, 18, 20, 30);
      expect(
        weekRangeLabel(s, s.add(const Duration(days: 7)), 'fa'),
        '۲۸ آذر تا ۴ دی',
      );
    });
  });

  test('timeLeftInWeek uses days, then hours', () {
    final end = DateTime.utc(2026, 12, 4, 20, 30);
    expect(timeLeftInWeek(end, DateTime.utc(2026, 11, 29, 19, 21)).days, 5);
    final h = timeLeftInWeek(end, DateTime.utc(2026, 12, 4, 15, 0));
    expect((h.days, h.hours), (0, 5));
    expect(timeLeftInWeek(end, DateTime.utc(2026, 12, 4, 20, 10)).hours, 1);
    expect(timeLeftInWeek(end, DateTime.utc(2026, 12, 5)).hours, 0);
  });

  test('TopWeek falls back to the computed week when fields are missing', () {
    final w = TopWeek.fromJson({}, now: DateTime.utc(2026, 11, 29, 19));
    expect(w.weekStart, DateTime.utc(2026, 11, 27, 20, 30));
    expect(w.weekEnd, DateTime.utc(2026, 12, 4, 20, 30));
    expect(w.items, isEmpty);
  });
}
