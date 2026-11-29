// "Top of the week" page renders the ranking in Persian (RTL) and English.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/l10n/app_localizations.dart';

/// No Isar in widget tests: default settings.
class _FakeSettings extends Settings {
  @override
  AppSettings build() => AppSettings();
}

StarsRepository _repo(List<Map<String, Object>> items) => StarsRepository(
  baseUrl: 'https://nova.test',
  appKey: 'k',
  deviceId: () async => '3f2b8c1e-9a4d-4c7e-8b1a-0d2e3f4a5b6c',
  httpClient: MockClient((req) async {
    final body = req.url.path == '/v1/top-week'
        ? {
            'schemaVersion': 1,
            'week': '2026-11-28',
            'weekStart': '2026-11-27T20:30:00.000Z',
            'weekEnd': '2026-12-04T20:30:00.000Z',
            'count': items.length,
            'items': items,
          }
        : {'starred': {}};
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }),
);

Widget _app(StarsRepository repo, Locale locale) => ProviderScope(
  overrides: [
    starsRepositoryProvider.overrideWithValue(repo),
    settingsProvider.overrideWith(_FakeSettings.new),
  ],
  child: MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: const TopWeekScreen(),
  ),
);

void main() {
  testWidgets('lists ranked songs in Persian with the Jalali week', (t) async {
    await t.pumpWidget(
      _app(
        _repo([
          {
            'rank': 1,
            'trackId': 'yt:a',
            'title': 'آهنگ یک',
            'artist': 'خواننده',
            'stars': 12,
          },
          {
            'rank': 2,
            'trackId': 'yt:b',
            'title': 'Song Two',
            'artist': 'Artist',
            'stars': 1,
          },
        ]),
        const Locale('fa'),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('تاپ هفته'), findsOneWidget);
    expect(find.text('۷ تا ۱۳ آذر'), findsOneWidget);
    expect(find.text('آهنگ یک'), findsOneWidget);
    expect(find.text('Song Two'), findsOneWidget);
    expect(
      Directionality.of(t.element(find.text('آهنگ یک'))),
      TextDirection.rtl,
    );
    expect(find.byKey(const Key('weekly_star_button')), findsNWidgets(2));
  });

  testWidgets('shows the empty state when nobody starred yet', (t) async {
    await t.pumpWidget(_app(_repo(const []), const Locale('en')));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Top of the week'), findsOneWidget);
    expect(find.text('NO STARS YET THIS WEEK'), findsOneWidget);
    expect(find.text('Nov 28 – Dec 4'), findsOneWidget);
  });
}
