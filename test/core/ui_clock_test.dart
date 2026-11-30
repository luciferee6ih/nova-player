import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/utils/duration_format.dart';
import 'package:nova_player/core/utils/ui_utils.dart';

void main() {
  test('Latin clock is unchanged', () {
    expect(
      UiUtils.formatPlaybackDuration(const Duration(minutes: 3, seconds: 7)),
      '03:07',
    );
  });

  test('Persian clock: Persian digits inside an LTR isolate', () {
    final s = UiUtils.formatPlaybackDuration(
      const Duration(minutes: 12, seconds: 5),
      digits: DigitStyle.persian,
    );
    expect(s, '\u2066۱۲:۰۵\u2069');
    expect(stripBidiIsolates(s), '۱۲:۰۵');
    expect(toLatinDigits(stripBidiIsolates(s)), '12:05');
  });

  test('persianTotalMinutes', () {
    expect(persianTotalMinutes(65, 'fa'), '۱ ساعت و ۵ دقیقه');
    expect(persianTotalMinutes(7, 'fa'), '۷ دقیقه');
    expect(persianTotalMinutes(0, 'fa'), '۰ دقیقه');
    expect(persianTotalMinutes(65, 'en'), isNull);
  });

  testWidgets('UiUtils.clock follows the locale', (tester) async {
    late String fa;
    late String en;
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('fa'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: Builder(
          builder: (c) {
            fa = UiUtils.clock(c, const Duration(seconds: 75));
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('en'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: Builder(
          builder: (c) {
            en = UiUtils.clock(c, const Duration(seconds: 75));
            return const SizedBox();
          },
        ),
      ),
    );
    expect(fa, '\u2066۰۱:۱۵\u2069');
    expect(en, '01:15');
  });
}
