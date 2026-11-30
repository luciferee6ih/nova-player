import 'package:nova_player/core/utils/duration_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatTrackTime (latin)', () {
    test('formats zero duration as 0:00', () {
      expect(formatTrackTime(Duration.zero), '0:00');
    });

    test('formats seconds under one minute with zero-padded seconds', () {
      expect(formatTrackTime(const Duration(seconds: 5)), '0:05');
      expect(
        formatTrackTime(const Duration(minutes: 3, seconds: 7)),
        '3:07',
      );
    });

    test('truncates milliseconds instead of rounding up', () {
      expect(
        formatTrackTime(const Duration(seconds: 59, milliseconds: 999)),
        '0:59',
      );
      expect(
        formatTrackTime(
          const Duration(minutes: 3, seconds: 7, milliseconds: 999),
        ),
        '3:07',
      );
      expect(
        formatTrackTime(
          const Duration(minutes: 59, seconds: 59, milliseconds: 999),
        ),
        '59:59',
      );
    });

    test('formats exact one hour and multi-hour durations as h:mm:ss', () {
      expect(formatTrackTime(const Duration(hours: 1)), '1:00:00');
      expect(
        formatTrackTime(const Duration(hours: 12, minutes: 3, seconds: 9)),
        '12:03:09',
      );
      expect(formatTrackTime(const Duration(hours: 100)), '100:00:00');
    });

    test('respects forceHours for durations under one hour', () {
      expect(
        formatTrackTime(Duration.zero, forceHours: true),
        '0:00:00',
      );
      expect(
        formatTrackTime(
          const Duration(minutes: 3, seconds: 7),
          forceHours: true,
        ),
        '0:03:07',
      );
    });

    test('formats negative durations as 0:00', () {
      expect(formatTrackTime(const Duration(seconds: -1)), '0:00');
      expect(formatTrackTime(const Duration(minutes: -5)), '0:00');
    });
  });

  group('formatTrackTime (persian & bidi isolate)', () {
    test('converts digits to Persian and wraps output in U+2066 and U+2069', () {
      final result = formatTrackTime(
        const Duration(minutes: 3, seconds: 7),
        digits: DigitStyle.persian,
      );

      expect(result, '\u2066۳:۰۷\u2069');
      expect(result.codeUnits.first, 0x2066);
      expect(result.codeUnits.last, 0x2069);
      expect(result.substring(1, result.length - 1), '۳:۰۷');
    });

    test('formats 100 hours in Persian inside LTR isolate', () {
      final result = formatTrackTime(
        const Duration(hours: 100, minutes: 5, seconds: 9),
        digits: DigitStyle.persian,
      );

      expect(result.codeUnits.first, 0x2066);
      expect(result.codeUnits.last, 0x2069);
      expect(result, '\u2066۱۰۰:۰۵:۰۹\u2069');
    });

    test('does not wrap Latin output in isolate characters', () {
      final result = formatTrackTime(
        const Duration(minutes: 3, seconds: 7),
        digits: DigitStyle.latin,
      );

      expect(result.codeUnits.first, isNot(0x2066));
      expect(result.codeUnits.last, isNot(0x2069));
    });
  });

  group('formatRemaining', () {
    test('formats remaining time with leading minus in Latin', () {
      expect(
        formatRemaining(
          const Duration(minutes: 1, seconds: 15),
          const Duration(minutes: 4, seconds: 22),
        ),
        '-3:07',
      );
      expect(
        formatRemaining(
          const Duration(minutes: 5),
          const Duration(minutes: 3),
        ),
        '-0:00',
      );
    });

    test('places minus sign inside U+2066..U+2069 isolate for Persian', () {
      final result = formatRemaining(
        const Duration(minutes: 1, seconds: 15),
        const Duration(minutes: 4, seconds: 22),
        digits: DigitStyle.persian,
      );

      expect(result.codeUnits.first, 0x2066);
      expect(result.codeUnits[1], 0x002D); // '-'
      expect(result.codeUnits.last, 0x2069);
      expect(result, '\u2066-۳:۰۷\u2069');
    });

    test('clamps remaining time to -0:00 when position exceeds total', () {
      final result = formatRemaining(
        const Duration(minutes: 10),
        const Duration(minutes: 3),
        digits: DigitStyle.persian,
      );

      expect(result, '\u2066-۰:۰۰\u2069');
      expect(result.codeUnits.first, 0x2066);
      expect(result.codeUnits.last, 0x2069);
    });
  });

  group('formatLongDuration', () {
    test('formats English long durations and omits zero parts', () {
      expect(formatLongDuration(Duration.zero, persian: false), '0 sec');
      expect(
        formatLongDuration(const Duration(seconds: 30), persian: false),
        '30 sec',
      );
      expect(
        formatLongDuration(
          const Duration(seconds: 59, milliseconds: 999),
          persian: false,
        ),
        '59 sec',
      );
      expect(
        formatLongDuration(const Duration(minutes: 45), persian: false),
        '45 min',
      );
      expect(
        formatLongDuration(const Duration(hours: 2), persian: false),
        '2 hr',
      );
      expect(
        formatLongDuration(
          const Duration(hours: 1, minutes: 5),
          persian: false,
        ),
        '1 hr 5 min',
      );
    });

    test('formats Persian long durations with Persian digits and omits zero parts', () {
      expect(formatLongDuration(Duration.zero, persian: true), '۰ ثانیه');
      expect(
        formatLongDuration(const Duration(seconds: 30), persian: true),
        '۳۰ ثانیه',
      );
      expect(
        formatLongDuration(const Duration(minutes: 45), persian: true),
        '۴۵ دقیقه',
      );
      expect(
        formatLongDuration(const Duration(hours: 2), persian: true),
        '۲ ساعت',
      );
      expect(
        formatLongDuration(
          const Duration(hours: 1, minutes: 5),
          persian: true,
        ),
        '۱ ساعت و ۵ دقیقه',
      );
    });

    test('handles negative duration in formatLongDuration as zero seconds', () {
      expect(
        formatLongDuration(const Duration(seconds: -12), persian: false),
        '0 sec',
      );
      expect(
        formatLongDuration(const Duration(seconds: -12), persian: true),
        '۰ ثانیه',
      );
    });
  });

  group('digit conversion helpers', () {
    test('toPersianDigits converts both Latin and Arabic-Indic digits', () {
      expect(toPersianDigits('0123456789'), '۰۱۲۳۴۵۶۷۸۹');
      expect(toPersianDigits('٠١٢٣٤٥٦٧٨٩'), '۰۱۲۳۴۵۶۷۸۹');
      expect(toPersianDigits('Track 03: ٤٥'), 'Track ۰۳: ۴۵');
    });

    test('toLatinDigits converts both Persian and Arabic-Indic digits', () {
      expect(toLatinDigits('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
      expect(toLatinDigits('٠١٢٣٤٥٦٧٨٩'), '0123456789');
      expect(toLatinDigits('آهنگ ۰۳: ٤٥'), 'آهنگ 03: 45');
    });

    test('round-trips mixed Latin and Persian text via toLatinDigits(toPersianDigits(x))', () {
      const mixed = 'NOVA Player v2.0 - Track 12:34 (آهنگ شماره 59)';
      expect(toLatinDigits(toPersianDigits(mixed)), mixed);
    });
  });

  group('clampPosition', () {
    test('clamps negative position to zero and position above total to total', () {
      const total = Duration(minutes: 3, seconds: 30);

      expect(
        clampPosition(const Duration(seconds: -5), total),
        Duration.zero,
      );
      expect(
        clampPosition(const Duration(minutes: 1, seconds: 20), total),
        const Duration(minutes: 1, seconds: 20),
      );
      expect(
        clampPosition(const Duration(minutes: 5), total),
        total,
      );
    });

    test('returns Duration.zero when total is zero or negative', () {
      expect(
        clampPosition(const Duration(seconds: 10), Duration.zero),
        Duration.zero,
      );
      expect(
        clampPosition(
          const Duration(seconds: 10),
          const Duration(seconds: -30),
        ),
        Duration.zero,
      );
    });
  });
}
