// Client audit (1.4): a tapped row shows a spinner until its stream
// resolves and a newer tap takes the spinner over; the YouTube Music
// artist page has loading, error (with retry) and empty states.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/playback/client_playback.dart';
import 'package:nova_player/features/client/presentation/client_artist_page.dart';
import 'package:nova_player/features/client/presentation/client_playlist_page.dart';
import 'package:nova_player/features/client/providers/client_pages_providers.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';

class _FakeSettings extends Settings {
  @override
  AppSettings build() => AppSettings();
}

class _FakePlayback extends Playback {
  @override
  PlaybackState build() => PlaybackState();
}

/// Every play request waits on its own completer until the test ends it.
class _SlowPlayback extends ClientPlayback {
  _SlowPlayback(super.ref);
  final List<Completer<ClientPlayResult>> pending = [];

  Future<ClientPlayResult> _wait() {
    final c = Completer<ClientPlayResult>();
    pending.add(c);
    return c.future;
  }

  @override
  Future<ClientPlayResult> play(
    List<ClientQueueEntry> entries,
    int index, {
    bool preferMrtehran = false,
  }) => _wait();

  @override
  Future<ClientPlayResult> playTracks(List<ClientTrack> tracks, int index) =>
      _wait();

  @override
  Future<ClientPlayResult> playTopWeek(items, int index) => _wait();
}

ClientTrack _t(int i) => ClientTrack(
  title: 'Song $i',
  artists: const [ClientArtistRef('Artist')],
  ytVideoId: 'video$i',
  source: ClientSource.ytm,
);

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
  overrides: [
    settingsProvider.overrideWith(_FakeSettings.new),
    playbackProvider.overrideWith(_FakePlayback.new),
    ...overrides,
  ],
  child: MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  ),
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('playlist rows: spinner while resolving, a newer tap takes it', (
    t,
  ) async {
    late _SlowPlayback slow;
    final tracks = [for (var i = 0; i < 3; i++) _t(i)];
    await t.pumpWidget(
      _app(
        ClientPlaylistPage(
          playlist: ClientPlaylist(
            title: 'Mix',
            tracks: tracks,
            source: ClientSource.ytm,
          ),
        ),
        [
          clientPlaybackProvider.overrideWith(
            (ref) => slow = _SlowPlayback(ref),
          ),
        ],
      ),
    );
    await _settle(t);
    Finder spinnerIn(String title) => find.descendant(
      of: find
          .ancestor(of: find.text(title), matching: find.byType(InkWell))
          .first,
      matching: find.byType(CircularProgressIndicator),
    );

    await t.tap(find.text('Song 0'));
    await t.pump();
    expect(spinnerIn('Song 0'), findsOneWidget);

    await t.tap(find.text('Song 2'));
    await t.pump();
    expect(slow.pending, hasLength(2), reason: 'the newer tap is not ignored');
    expect(spinnerIn('Song 0'), findsNothing);
    expect(spinnerIn('Song 2'), findsOneWidget);

    // The older request ends (superseded): the newer spinner stays.
    slow.pending[0].complete(ClientPlayResult.superseded);
    await t.pump();
    expect(spinnerIn('Song 2'), findsOneWidget);

    slow.pending[1].complete(ClientPlayResult.played);
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('top of the week rows show a spinner while resolving', (t) async {
    late _SlowPlayback slow;
    final repo = StarsRepository(
      baseUrl: 'https://nova.test',
      appKey: 'k',
      deviceId: () async => 'dev',
      httpClient: MockClient((req) async {
        final body = req.url.path == '/v1/top-week'
            ? {
                'schemaVersion': 1,
                'week': '2026-11-28',
                'weekStart': 'Sat 2026-11-28 12:00 AM (UTC+03:30)',
                'weekEnd': 'Sat 2026-12-05 12:00 AM (UTC+03:30)',
                'count': 1,
                'items': [
                  {
                    'rank': 1,
                    'trackId': 'yt:a',
                    'title': 'Song A',
                    'artist': 'X',
                    'stars': 3,
                  },
                ],
              }
            : {'starred': {}};
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await t.pumpWidget(
      _app(const TopWeekScreen(), [
        starsRepositoryProvider.overrideWithValue(repo),
        clientPlaybackProvider.overrideWith((ref) => slow = _SlowPlayback(ref)),
      ]),
    );
    await _settle(t);
    await t.tap(find.text('Song A'));
    await t.pump();
    expect(find.byKey(const ValueKey('top_week_row_loading')), findsOneWidget);
    slow.pending.single.complete(ClientPlayResult.played);
    await t.pump();
    expect(find.byKey(const ValueKey('top_week_row_loading')), findsNothing);
  });

  group('artist page', () {
    void tall(WidgetTester t) {
      t.view.physicalSize = const Size(1080, 3600);
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.reset);
    }

    const seed = ClientArtist(
      name: 'Shadmehr',
      ytBrowseId: 'UCartist',
      source: ClientSource.ytm,
    );

    testWidgets('top songs and shelves', (t) async {
      tall(t);
      await t.pumpWidget(
        _app(const ClientArtistPage(artist: seed), [
          clientArtistProvider.overrideWith(
            (ref, id) async => ClientArtist(
              name: 'Shadmehr Aghili',
              ytBrowseId: id,
              subtitle: '2M subscribers',
              topTracks: [_t(0), _t(1)],
              sections: [
                ClientSection(
                  title: 'Albums',
                  items: const [
                    ClientAlbum(
                      title: 'Taghdir',
                      ytPlaylistId: 'OLAK1',
                      source: ClientSource.ytm,
                    ),
                  ],
                ),
              ],
              source: ClientSource.ytm,
            ),
          ),
        ]),
      );
      await _settle(t);
      expect(find.text('Shadmehr Aghili'), findsOneWidget);
      expect(find.byKey(const ValueKey('client_artist_top')), findsOneWidget);
      expect(find.text('Song 1'), findsOneWidget);
      expect(find.text('Albums'), findsOneWidget);
      expect(find.text('Taghdir'), findsOneWidget);
    });

    testWidgets('error with retry, then content', (t) async {
      tall(t);
      var calls = 0;
      await t.pumpWidget(
        _app(const ClientArtistPage(artist: seed), [
          clientArtistProvider.overrideWith((ref, id) async {
            if (calls++ == 0) throw Exception('network');
            return ClientArtist(
              name: 'Shadmehr',
              topTracks: [_t(5)],
              source: ClientSource.ytm,
            );
          }),
        ]),
      );
      await _settle(t);
      expect(find.byKey(const ValueKey('client_artist_error')), findsOneWidget);
      await t.tap(find.text('Retry'));
      await _settle(t);
      expect(find.byKey(const ValueKey('client_artist_error')), findsNothing);
      expect(find.text('Song 5'), findsOneWidget);
    });

    testWidgets('empty artist', (t) async {
      tall(t);
      await t.pumpWidget(
        _app(const ClientArtistPage(artist: seed), [
          clientArtistProvider.overrideWith(
            (ref, id) async =>
                const ClientArtist(name: 'Nobody', source: ClientSource.ytm),
          ),
        ]),
      );
      await _settle(t);
      expect(find.byKey(const ValueKey('client_artist_empty')), findsOneWidget);
      expect(
        find.text('Nothing from this artist to show yet.'),
        findsOneWidget,
      );
    });
  });
}
