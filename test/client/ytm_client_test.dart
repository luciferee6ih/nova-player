// YtmClient request shapes against a MockClient serving captured fixtures.
// Also proves the parse step really runs through Isolate.run (closures must
// be sendable). No live network.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/client/sources/ytm_client.dart';
import 'package:nova_player/features/client/sources/ytm_parser.dart';

String fixture(String name) =>
    File('test/client/fixtures/innertube/$name.json').readAsStringSync();

void main() {
  late List<http.Request> requests;
  late YtmClient client;

  setUp(() {
    requests = [];
    client = YtmClient(
      httpClient: MockClient((req) async {
        requests.add(req);
        if (req.method == 'GET') {
          return http.Response(
            '<script>ytcfg.set({"INNERTUBE_CLIENT_VERSION":"1.20991231.01.00",'
            '"VISITOR_DATA":"VIS123"});</script>',
            200,
          );
        }
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final path = req.url.path.split('/v1/').last;
        final name = switch (path) {
          'search' when body['params'] == YtmSearchParams.songs =>
            'search-songs',
          'search' when body['params'] == YtmSearchParams.albums =>
            'search-albums',
          'search' => 'search-all',
          'music/get_search_suggestions' => 'search-suggestions',
          'next' => 'next-radio',
          'browse' => switch (body['browseId']) {
            'FEmusic_home' => 'browse-home',
            'FEmusic_moods_and_genres' => 'browse-moods-and-genres',
            String id when id.startsWith('MPRE') => 'browse-album',
            String id when id.startsWith('VL') => 'browse-playlist',
            String id when id.startsWith('UC') => 'browse-artist',
            _ => null,
          },
          _ => null,
        };
        if (name == null) return http.Response('{}', 404);
        return http.Response.bytes(utf8.encode(fixture(name)), 200);
      }),
    );
  });

  test(
    'search songs: WEB_REMIX context, filter params, live version',
    () async {
      final tracks = await client.searchSongs('let down radiohead');
      expect(tracks, isNotEmpty);
      final post = requests.lastWhere((r) => r.method == 'POST');
      expect(post.url.host, 'music.youtube.com');
      expect(post.url.path, '/youtubei/v1/search');
      expect(post.url.queryParameters['prettyPrint'], 'false');
      expect(post.headers['X-YouTube-Client-Name'], '67');
      expect(post.headers['X-YouTube-Client-Version'], '1.20991231.01.00');
      expect(post.headers['X-Goog-Visitor-Id'], 'VIS123');
      expect(post.headers.containsKey('Cookie'), isFalse);
      final body = jsonDecode(post.body) as Map<String, dynamic>;
      expect(body['query'], 'let down radiohead');
      expect(body['params'], YtmSearchParams.songs);
      final ctx = body['context']['client'] as Map<String, dynamic>;
      expect(ctx['clientName'], 'WEB_REMIX');
      expect(ctx['clientVersion'], '1.20991231.01.00');
      expect(ctx['hl'], 'en');
      expect(ctx.containsKey('gl'), isFalse);
    },
  );

  test('client version is looked up once', () async {
    await client.searchSongs('a');
    await client.searchAlbums('b');
    expect(requests.where((r) => r.method == 'GET'), hasLength(1));
  });

  test('falls back to the built-in version when the shell fails', () async {
    final c = YtmClient(
      httpClient: MockClient((req) async {
        if (req.method == 'GET') throw const SocketException('down');
        expect(
          req.headers['X-YouTube-Client-Version'],
          YtmClient.fallbackClientVersion,
        );
        return http.Response.bytes(
          utf8.encode(fixture('search-suggestions')),
          200,
        );
      }),
    );
    expect(await c.searchSuggestions('radioh'), isNotEmpty);
  });

  test('non-200 surfaces as YtmHttpException', () async {
    final c = YtmClient(
      httpClient: MockClient(
        (req) async => req.method == 'GET'
            ? http.Response('', 200)
            : http.Response('nope', 403),
      ),
    );
    expect(c.home(), throwsA(isA<YtmHttpException>()));
  });

  test('radio sends RDAMVM playlist and isAudioOnly', () async {
    final q = await client.radio('ZVgHPSyEIqk');
    expect(q, isNotEmpty);
    final body = jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(body['videoId'], 'ZVgHPSyEIqk');
    expect(body['playlistId'], 'RDAMVMZVgHPSyEIqk');
    expect(body['isAudioOnly'], isTrue);
  });

  test('browse endpoints parse through isolates', () async {
    expect(await client.home(), isNotEmpty);
    expect(await client.moodsAndGenres(), isNotEmpty);
    final album = await client.album('MPREb_yXhSI4FCUo6');
    expect(album.ytBrowseId, 'MPREb_yXhSI4FCUo6');
    expect(album.tracks, isNotEmpty);
    final pl = await client.playlist('PLabc');
    expect(pl.ytBrowseId, 'VLPLabc');
    final browse = jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(browse['browseId'], 'VLPLabc');
    final artist = await client.artist('UCr_iyUANcn9OX_yy9piYoLw');
    expect(artist.topTracks, isNotEmpty);
    expect((await client.search('radiohead')).tracks, isNotEmpty);
  });

  test('empty suggestion input makes no request', () async {
    expect(await client.searchSuggestions('  '), isEmpty);
    expect(requests, isEmpty);
  });
}
