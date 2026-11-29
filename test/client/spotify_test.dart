// Spotify PKCE + parser tests. No network: the HTTP layer is a MockClient.
// The JSON below is hand-written from Spotify's documented Web API shapes
// (post-February-2026 `items`/`item` playlist rows); no real capture exists
// in the repo.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/sources/spotify_auth.dart';
import 'package:nova_player/features/client/sources/spotify_client.dart';

Map<String, dynamic> trackJson(String id, String name, {String? isrc}) => {
  'type': 'track',
  'id': id,
  'name': name,
  'duration_ms': 299000,
  'explicit': false,
  'is_local': false,
  'artists': [
    {'id': 'a1', 'name': 'Radiohead'},
  ],
  'album': {
    'id': 'al1',
    'name': 'OK Computer',
    'images': [
      {'url': 'https://i.scdn.co/image/640', 'width': 640, 'height': 640},
      {'url': 'https://i.scdn.co/image/64', 'width': 64, 'height': 64},
    ],
  },
  'external_ids': ?(isrc == null ? null : {'isrc': isrc}),
};

void main() {
  group('PKCE', () {
    test('RFC 7636 appendix B test vector', () {
      expect(
        Pkce.challengeFor('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('verifier length and alphabet', () {
      final v = Pkce.generateVerifier(random: Random(1));
      expect(v.length, 64);
      expect(RegExp(r'^[A-Za-z0-9\-._~]+$').hasMatch(v), isTrue);
      expect(Pkce.generateVerifier(length: 43).length, 43);
      expect(Pkce.generateVerifier(length: 128).length, 128);
      expect(() => Pkce.generateVerifier(length: 42), throwsArgumentError);
      expect(() => Pkce.generateVerifier(length: 129), throwsArgumentError);
    });

    test('challenge is unpadded base64url of 32 bytes', () {
      final p = Pkce.generate();
      expect(p.challenge.length, 43);
      expect(p.challenge.contains('='), isFalse);
      expect(p.challenge.contains('+'), isFalse);
      expect(p.challenge.contains('/'), isFalse);
      expect(Pkce.challengeFor(p.verifier), p.challenge);
    });

    test('verifiers are random', () {
      expect(Pkce.generateVerifier(), isNot(Pkce.generateVerifier()));
    });
  });

  group('SpotifyAuth', () {
    final auth = SpotifyAuth(
      clientId: 'test-client',
      redirectUri: 'novaplayer://spotify-auth',
      scopes: const ['user-library-read', 'playlist-read-private'],
    );

    test('authorize URL carries PKCE parameters and no secret', () {
      const pkce = PkcePair('verifier', 'challenge');
      final u = auth.authorizeUrl(pkce: pkce, state: 'st');
      expect(u.host, 'accounts.spotify.com');
      expect(u.queryParameters['response_type'], 'code');
      expect(u.queryParameters['code_challenge_method'], 'S256');
      expect(u.queryParameters['code_challenge'], 'challenge');
      expect(u.queryParameters['client_id'], 'test-client');
      expect(u.queryParameters['state'], 'st');
      expect(
        u.queryParameters['scope'],
        'user-library-read playlist-read-private',
      );
      expect(u.queryParameters.containsKey('client_secret'), isFalse);
      expect(u.queryParameters.containsKey('code_verifier'), isFalse);
    });

    test('unconfigured client id disables auth', () {
      final off = SpotifyAuth(
        clientId: '',
        redirectUri: 'x://y',
        scopes: const [],
      );
      expect(off.isConfigured, isFalse);
      expect(
        () => off.authorizeUrl(pkce: Pkce.generate(), state: 's'),
        throwsA(isA<SpotifyAuthException>()),
      );
    });

    test('redirect parsing checks state and error', () {
      expect(
        auth.codeFromRedirect(
          Uri.parse('novaplayer://spotify-auth?code=abc&state=st'),
          expectedState: 'st',
        ),
        'abc',
      );
      expect(
        () => auth.codeFromRedirect(
          Uri.parse('novaplayer://spotify-auth?code=abc&state=evil'),
          expectedState: 'st',
        ),
        throwsA(isA<SpotifyAuthException>()),
      );
      expect(
        () => auth.codeFromRedirect(
          Uri.parse('novaplayer://spotify-auth?error=access_denied&state=st'),
          expectedState: 'st',
        ),
        throwsA(isA<SpotifyAuthException>()),
      );
    });

    test('code exchange and refresh send PKCE form fields', () async {
      final bodies = <Map<String, String>>[];
      final mock = MockClient((req) async {
        bodies.add(Uri.splitQueryString(req.body));
        final refresh = bodies.last['grant_type'] == 'refresh_token';
        return http.Response(
          jsonEncode({
            'access_token': refresh ? 'at2' : 'at1',
            'expires_in': 3600,
            if (!refresh) 'refresh_token': 'rt1',
          }),
          200,
        );
      });
      final a = SpotifyAuth(
        clientId: 'cid',
        redirectUri: 'novaplayer://spotify-auth',
        scopes: const [],
        httpClient: mock,
      );
      final t1 = await a.exchangeCode(code: 'c', verifier: 'v');
      expect(t1.accessToken, 'at1');
      expect(t1.refreshToken, 'rt1');
      expect(bodies.first, {
        'grant_type': 'authorization_code',
        'code': 'c',
        'redirect_uri': 'novaplayer://spotify-auth',
        'client_id': 'cid',
        'code_verifier': 'v',
      });
      final t2 = await a.refresh(t1);
      expect(t2.accessToken, 'at2');
      expect(t2.refreshToken, 'rt1', reason: 'kept when not rotated');
      expect(bodies.last['grant_type'], 'refresh_token');
      expect(bodies.last['refresh_token'], 'rt1');
      expect(bodies.last.containsKey('client_secret'), isFalse);
    });

    test('token expiry with margin and JSON round trip', () {
      final now = DateTime(2026, 1, 1, 12);
      final t = SpotifyToken.fromTokenResponse({
        'access_token': 'a',
        'expires_in': 3600,
        'refresh_token': 'r',
      }, now: now);
      expect(t.isExpired(now: now), isFalse);
      expect(
        t.isExpired(now: now.add(const Duration(minutes: 59, seconds: 30))),
        isTrue,
      );
      final back = SpotifyToken.fromJson(t.toJson());
      expect(back.accessToken, 'a');
      expect(back.refreshToken, 'r');
      expect(back.expiresAt.isAtSameMomentAs(t.expiresAt), isTrue);
    });
  });

  group('Spotify parsers', () {
    test('track with ISRC', () {
      final tr = parseSpotifyTrack(
        trackJson('t1', 'Let Down', isrc: 'gbaye9700123'),
      )!;
      expect(tr.title, 'Let Down');
      expect(tr.primaryArtist, 'Radiohead');
      expect(tr.artists.first.spotifyId, 'a1');
      expect(tr.album, 'OK Computer');
      expect(tr.duration, const Duration(seconds: 299));
      expect(tr.artworkUrl, 'https://i.scdn.co/image/640');
      expect(tr.isrc, 'GBAYE9700123');
      expect(tr.source, ClientSource.spotify);
      expect(tr.isPlayable, isFalse);
    });

    test('ISRC is optional', () {
      expect(parseSpotifyTrack(trackJson('t1', 'X'))!.isrc, isNull);
    });

    test('skips local files, episodes and null rows', () {
      expect(
        parseSpotifyTrack({...trackJson('t', 'x'), 'is_local': true}),
        isNull,
      );
      expect(
        parseSpotifyTrack({...trackJson('t', 'x'), 'type': 'episode'}),
        isNull,
      );
      expect(parseSpotifyTrack(null), isNull);
    });

    test('playlist items page: new `item` and legacy `track` shapes', () {
      final page = parseSpotifyTrackPage({
        'items': [
          {'added_at': 'x', 'track': true, 'item': trackJson('t1', 'One')},
          {'added_at': 'x', 'track': trackJson('t2', 'Two')},
          {'added_at': 'x', 'item': null, 'track': null},
        ],
        'next': 'https://api.spotify.com/v1/playlists/p/items?offset=50',
        'total': 3,
      });
      expect(page.items.map((e) => e.spotifyTrackId), ['t1', 't2']);
      expect(page.next, isNotNull);
      expect(page.total, 3);
    });

    test('user playlists page', () {
      final page = parseSpotifyPlaylistPage({
        'items': [
          {
            'id': 'p1',
            'name': 'Mine',
            'owner': {'display_name': 'Me'},
            'images': [
              {'url': 'https://img/1'},
            ],
            'items': {'total': 12},
          },
        ],
        'next': null,
      });
      expect(page.items.single.spotifyPlaylistId, 'p1');
      expect(page.items.single.owner, 'Me');
      expect(page.items.single.trackCount, 12);
      expect(page.next, isNull);
    });

    test('search response', () {
      final page = parseSpotifySearch({
        'tracks': {
          'items': [trackJson('t1', 'A'), trackJson('t2', 'B')],
          'next': null,
          'total': 2,
        },
      });
      expect(page.items, hasLength(2));
    });
  });

  group('SpotifyClient (mock HTTP)', () {
    SpotifyClient client(MockClient mock, SpotifyTokenStore store) =>
        SpotifyClient(
          auth: SpotifyAuth(
            clientId: 'cid',
            redirectUri: 'x://y',
            scopes: const [],
            httpClient: mock,
          ),
          tokenStore: store,
          httpClient: mock,
        );

    test('not signed in throws, disabled client throws', () async {
      final mock = MockClient((_) async => http.Response('{}', 200));
      expect(
        client(mock, InMemoryTokenStore()).likedSongs(),
        throwsA(isA<SpotifyNotSignedIn>()),
      );
      final off = SpotifyClient(
        auth: SpotifyAuth(clientId: '', redirectUri: 'x://y', scopes: const []),
        tokenStore: InMemoryTokenStore(),
        httpClient: mock,
      );
      expect(off.isEnabled, isFalse);
      expect(off.likedSongs(), throwsA(isA<SpotifyDisabled>()));
    });

    test('follows `next`, refreshes an expired token, uses /items', () async {
      final paths = <String>[];
      final mock = MockClient((req) async {
        if (req.url.host == 'accounts.spotify.com') {
          return http.Response(
            jsonEncode({'access_token': 'fresh', 'expires_in': 3600}),
            200,
          );
        }
        expect(req.headers['authorization'], 'Bearer fresh');
        paths.add(req.url.toString());
        if (req.url.queryParameters['offset'] == '50') {
          return http.Response(
            jsonEncode({
              'items': [
                {'item': trackJson('t2', 'Two')},
              ],
              'next': null,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'items': [
              {'item': trackJson('t1', 'One')},
            ],
            'next':
                'https://api.spotify.com/v1/playlists/p/items?offset=50&limit=50',
          }),
          200,
        );
      });
      final store = InMemoryTokenStore();
      await store.write(
        SpotifyToken(
          accessToken: 'old',
          refreshToken: 'rt',
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      );
      final tracks = await client(mock, store).playlistTracks('p');
      expect(tracks.map((t) => t.spotifyTrackId), ['t1', 't2']);
      expect(paths.first, contains('/v1/playlists/p/items'));
      expect((await store.read())!.accessToken, 'fresh');
      expect((await store.read())!.refreshToken, 'rt');
    });

    test('search pages in 10s (Development Mode limit)', () async {
      final offsets = <String>[];
      final mock = MockClient((req) async {
        offsets.add(
          '${req.url.queryParameters['offset']}/${req.url.queryParameters['limit']}',
        );
        return http.Response(
          jsonEncode({
            'tracks': {
              'items': [trackJson('t${offsets.length}', 'X')],
              'next': 'more',
            },
          }),
          200,
        );
      });
      final store = InMemoryTokenStore();
      await store.write(
        SpotifyToken(
          accessToken: 'a',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
      );
      final r = await client(mock, store).searchTracks('q', count: 25);
      expect(offsets, ['0/10', '10/10', '20/10']);
      expect(r, hasLength(3));
    });
  });
}
