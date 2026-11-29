// The weekly star toggle: optimistic flip, rollback with a message on
// failure, and hidden without NOVA_API_BASE.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';

const _track = StarTrack(trackId: 'yt:abc', title: 'Song', artist: 'Artist');

Widget _app(List overrides, {Locale locale = const Locale('en')}) =>
    ProviderScope(
      overrides: [...overrides],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Scaffold(
          body: Center(child: WeeklyStarButton(track: _track)),
        ),
      ),
    );

StarsRepository _repo(MockClientHandler h) => StarsRepository(
  baseUrl: 'https://nova.test',
  appKey: 'k',
  deviceId: () async => '3f2b8c1e-9a4d-4c7e-8b1a-0d2e3f4a5b6c',
  httpClient: MockClient(h),
);

http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

Icon _icon(WidgetTester t) => t.widget<Icon>(
  find
      .descendant(
        of: find.byKey(const Key('weekly_star_button')),
        matching: find.byType(Icon),
      )
      .last,
);

void main() {
  testWidgets('hidden when NOVA_API_BASE is empty', (t) async {
    await t.pumpWidget(_app([starsRepositoryProvider.overrideWithValue(null)]));
    expect(find.byKey(const Key('weekly_star_button')), findsNothing);
  });

  testWidgets('stars optimistically and confirms', (t) async {
    final release = Completer<void>();
    final repo = _repo((req) async {
      if (req.url.path == '/v1/star/status') {
        return _json({
          'starred': {'yt:abc': false},
        });
      }
      await release.future;
      return _json({'trackId': 'yt:abc', 'starred': true, 'stars': 1});
    });
    await t.pumpWidget(_app([starsRepositoryProvider.overrideWithValue(repo)]));
    await t.pump(const Duration(milliseconds: 200)); // status debounce
    await t.pumpAndSettle();
    expect(_icon(t).icon, Icons.auto_awesome_outlined);

    await t.tap(find.byKey(const Key('weekly_star_button')));
    await t.pump();
    expect(_icon(t).icon, Icons.auto_awesome, reason: 'optimistic');
    expect(_icon(t).color, kWeeklyStarColor);

    release.complete();
    await t.pumpAndSettle();
    expect(_icon(t).icon, Icons.auto_awesome);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('rolls back and explains the weekly limit (Persian, RTL)', (
    t,
  ) async {
    final repo = _repo((req) async {
      if (req.url.path == '/v1/star/status') {
        return _json({
          'starred': {'yt:abc': false},
        });
      }
      return _json({
        'error': 'weekly star limit reached',
        'scope': 'device',
        'limit': 30,
        'retryAfter': 100,
      }, 429);
    });
    await t.pumpWidget(
      _app([
        starsRepositoryProvider.overrideWithValue(repo),
      ], locale: const Locale('fa')),
    );
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    expect(
      Directionality.of(t.element(find.byKey(const Key('weekly_star_button')))),
      TextDirection.rtl,
    );
    await t.tap(find.byKey(const Key('weekly_star_button')));
    await t.pumpAndSettle();
    expect(_icon(t).icon, Icons.auto_awesome_outlined, reason: 'rolled back');
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('30'), findsOneWidget);
  });

  testWidgets('unstars a track the server says is starred', (t) async {
    final methods = <String>[];
    final repo = _repo((req) async {
      methods.add(req.method);
      if (req.url.path == '/v1/star/status') {
        return _json({
          'starred': {'yt:abc': true},
        });
      }
      return _json({'trackId': 'yt:abc', 'starred': false, 'removed': true});
    });
    await t.pumpWidget(_app([starsRepositoryProvider.overrideWithValue(repo)]));
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    expect(_icon(t).icon, Icons.auto_awesome);
    await t.tap(find.byKey(const Key('weekly_star_button')));
    await t.pumpAndSettle();
    expect(_icon(t).icon, Icons.auto_awesome_outlined);
    expect(methods, ['GET', 'DELETE']);
  });

  test('week rollover forgets last week\'s flags', () async {
    var now = DateTime.utc(2026, 12, 4, 20, 0); // Friday 23:30 Tehran
    final repo = _repo(
      (req) async => _json({'trackId': 'yt:abc', 'starred': true}),
    );
    final c = ProviderContainer(
      overrides: [
        starsRepositoryProvider.overrideWithValue(repo),
        starsClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    await c.read(starredProvider.notifier).toggle(_track);
    expect(c.read(starredProvider).isStarred('yt:abc'), isTrue);
    now = DateTime.utc(2026, 12, 4, 21, 0); // Saturday 00:30 Tehran
    c.read(starredProvider.notifier).ensure('yt:other');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(c.read(starredProvider).starred.containsKey('yt:abc'), isFalse);
  });
}
