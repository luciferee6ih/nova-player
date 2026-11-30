import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/mrtehran/mrt_models.dart';
import 'package:nova_player/features/client/mrtehran/mrt_providers.dart';
import 'package:nova_player/features/client/mrtehran/mrt_repository.dart';

import 'fixtures/mrt_fixtures.dart';

MrtRepository repo(
  Future<http.Response> Function(http.Request) handler, {
  String base = 'https://w.test/',
}) => MrtRepository(
  baseUrl: base,
  appKey: 'app',
  deviceId: () async => 'dev-1',
  httpClient: MockClient(handler),
);

http.Response ok(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('models', () {
    test('track needs id and an https CDN audio URL', () {
      expect(MrtTrack.tryParse({'id': 'a'}), isNull);
      expect(
        MrtTrack.tryParse({'id': 'a', 'audio': 'https://evil.test/a.mp3'}),
        isNull,
      );
      final t = MrtTrack.tryParse(mrtTrackJson('T1', 'Delam', 'Yeganeh'))!;
      expect(t.duration, const Duration(seconds: 214));
      final c = t.toClientTrack();
      expect(c.source, ClientSource.mrtehran);
      expect(c.isDirect, isTrue);
      expect(c.canPlayNow, isTrue);
      expect(c.isPlayable, isFalse);
      expect(c.key, 'mrt:T1');
    });

    test('artists are split for the queue', () {
      final c = MrtTrack.tryParse(
        mrtTrackJson('S1', 'Gel Gel', 'Farzad Farzin & Mustafa Ceceli'),
      )!.toClientTrack();
      expect(c.artists.map((a) => a.name), ['Farzad Farzin', 'Mustafa Ceceli']);
    });

    test('home, search, artist parse fixtures', () {
      final home = MrtHome.parse(mrtHomeJson);
      expect(home.shelves.map((s) => s.id), [
        'slider',
        'newTracks',
        'weeklyTopSongs',
        'topPlaylists',
      ]);
      expect(home.shelves.last.kind, MrtShelfKind.playlists);
      final s = MrtSearchResults.parse(mrtSearchJson);
      expect(s.tracks, hasLength(3));
      expect(s.artists.first.followers, 154000);
      expect(s.albums.first.toClientPlaylist().mrtId, 'al:Al1');
      final a = MrtArtistPage.tryParse(mrtArtistJson, 'Ar1')!;
      expect(a.topSongs, hasLength(4));
      expect(a.similar.single.name, 'Reza Bahram');
      expect(MrtPlaylist.tryParse(mrtPlaylistJson('P', 'x'))!
          .toClientPlaylist()
          .mrtId, 'pl:P');
    });
  });

  group('repository', () {
    test('sends app key and device headers to /v1/mrt', () async {
      late http.Request seen;
      final r = repo((req) async {
        seen = req;
        return ok(mrtArtistJson);
      });
      await r.artist('Ar1');
      expect(seen.url.toString(), 'https://w.test/v1/mrt/artist/Ar1');
      expect(seen.headers['X-Nova-Key'], 'app');
      expect(seen.headers['X-Nova-Device'], 'dev-1');
    });

    test('maps status codes to typed failures', () async {
      for (final (code, f) in [
        (503, MrtFailure.notConfigured),
        (501, MrtFailure.notAvailable),
        (429, MrtFailure.rateLimited),
        (502, MrtFailure.upstream),
        (401, MrtFailure.unauthorized),
        (400, MrtFailure.badRequest),
      ]) {
        final r = repo((_) async => http.Response('{}', code));
        await expectLater(
          r.home(),
          throwsA(isA<MrtException>().having((e) => e.failure, 'f', f)),
        );
      }
    });

    test('network error and bad JSON', () async {
      final r1 = repo((_) async => throw Exception('down'));
      await expectLater(
        r1.home(),
        throwsA(isA<MrtException>().having((e) => e.failure, 'f', MrtFailure.network)),
      );
      final r2 = repo((_) async => http.Response('<html>', 200));
      await expectLater(
        r2.home(),
        throwsA(
          isA<MrtException>().having((e) => e.failure, 'f', MrtFailure.badResponse),
        ),
      );
    });

    test('caches answers and shares requests in flight', () async {
      var calls = 0;
      final r = repo((_) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return ok(mrtHomeJson);
      });
      await Future.wait([r.home(), r.home(), r.home()]);
      await r.home();
      expect(calls, 1);
    });

    test('rejects bad ids and pages before any request', () async {
      var calls = 0;
      final r = repo((_) async {
        calls++;
        return ok({});
      });
      expect(() => r.artist('a/b'), throwsA(isA<MrtException>()));
      expect(() => r.playlist('ok', page: 0), throwsA(isA<MrtException>()));
      expect(() => r.album('ok', page: 201), throwsA(isA<MrtException>()));
      expect(calls, 0);
    });

    test('empty base is not configured', () async {
      final r = repo((_) async => ok({}), base: '');
      expect(r.isEnabled, isFalse);
      await expectLater(r.home(), throwsA(isA<MrtException>()));
    });

    test('allTracks follows pages until end and dedupes', () async {
      final r = repo((req) async {
        final p = int.parse(req.url.queryParameters['page']!);
        return ok({
          'page': p,
          'tracks': [
            mrtTrackJson('A$p', 't$p', 'x'),
            mrtTrackJson('A1', 't1', 'x'),
          ],
          'end': p == 3,
        });
      });
      final all = await r.allTracks((p) => r.playlist('Pl', page: p));
      expect(all.map((t) => t.id), ['A1', 'A2', 'A3']);
    });

    test('search trims and caps the query', () async {
      late Uri seen;
      final r = repo((req) async {
        seen = req.url;
        return ok(mrtSearchJson);
      });
      expect((await r.search('   ')).isEmpty, isTrue);
      await r.search('  محسن   یگانه ');
      expect(seen.queryParameters['q'], 'محسن یگانه');
    });
  });

  group('matching', () {
    final results = [
      for (final j in mrtSearchJson['tracks']! as List)
        MrtTrack.tryParse(j)!.toClientTrack(),
    ];

    test('same title and artist match', () {
      final m = pickMrtMatch(
        const ClientTrack(
          title: 'Delam Tange',
          artists: [ClientArtistRef('Mohsen Yeganeh')],
          source: ClientSource.spotify,
        ),
        results,
      );
      expect(m?.mrtTrackId, 'Q1');
    });

    test('a different song or artist does not match', () {
      expect(
        pickMrtMatch(
          const ClientTrack(
            title: 'Delam Tange',
            artists: [ClientArtistRef('Someone Else')],
            source: ClientSource.spotify,
          ),
          results,
        ),
        isNull,
      );
      expect(
        pickMrtMatch(
          const ClientTrack(title: 'Unknown', source: ClientSource.spotify),
          results,
        ),
        isNull,
      );
    });

    test('Iran queries', () {
      expect(isIranQuery('persian pop'), isTrue);
      expect(isIranQuery('آهنگ غمگین'), isTrue);
      expect(isIranQuery('lofi beats'), isFalse);
    });
  });
}
