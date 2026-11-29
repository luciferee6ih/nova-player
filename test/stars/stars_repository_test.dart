// StarsRepository against a mock HTTP client (no network).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/features/stars/data/device_id_store.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';

const _device = '3f2b8c1e-9a4d-4c7e-8b1a-0d2e3f4a5b6c';

StarsRepository _repo(MockClientHandler handler) => StarsRepository(
  baseUrl: 'https://nova.example.workers.dev/',
  appKey: 'k123',
  deviceId: () async => _device,
  httpClient: MockClient(handler),
);

http.Response _json(Object body, [int status = 200, Map<String, String>? h]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8', ...?h},
    );

void main() {
  group('StarsRepository', () {
    test('POST /v1/star sends headers and body, parses result', () async {
      late http.Request seen;
      final repo = _repo((req) async {
        seen = req;
        return _json({
          'week': '2026-11-28',
          'weekStart': '2026-11-27T20:30:00.000Z',
          'weekEnd': '2026-12-04T20:30:00.000Z',
          'trackId': 'yt:abc_DEF-123',
          'starred': true,
          'already': false,
          'stars': 7,
        });
      });
      final r = await repo.star(
        StarTrack.youtube(
          videoId: 'abc_DEF-123',
          title: 'سلام',
          artist: 'Artist',
          artwork: 'http://insecure.example/a.jpg',
        ),
      );
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://nova.example.workers.dev/v1/star');
      expect(seen.headers['X-Nova-Key'], 'k123');
      expect(seen.headers['X-Nova-Device'], _device);
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['trackId'], 'yt:abc_DEF-123');
      expect(body['title'], 'سلام');
      expect(body['source'], 'ytm');
      expect(body.containsKey('artwork'), isFalse, reason: 'https only');
      expect(r.starred, isTrue);
      expect(r.already, isFalse);
      expect(r.stars, 7);
    });

    test('DELETE /v1/star sends the id in body and query', () async {
      late http.Request seen;
      final repo = _repo((req) async {
        seen = req;
        return _json({'trackId': 'lc:1', 'starred': false, 'removed': true});
      });
      final r = await repo.unstar('lc:1');
      expect(seen.method, 'DELETE');
      expect(seen.url.queryParameters['trackId'], 'lc:1');
      expect(jsonDecode(seen.body), {'trackId': 'lc:1'});
      expect(r.starred, isFalse);
      expect(r.removed, isTrue);
    });

    test('status reads the {id: bool} map and batches by 100', () async {
      final calls = <Uri>[];
      final repo = _repo((req) async {
        calls.add(req.url);
        final ids = req.url.queryParameters['trackIds']!.split(',');
        expect(req.headers['X-Nova-Device'], _device);
        return _json({
          'schemaVersion': 1,
          'starred': {for (final id in ids) id: id.endsWith('7')},
          'used': 3,
          'limit': 30,
        });
      });
      final ids = [for (var i = 0; i < 150; i++) 'lc:$i'];
      final flags = await repo.status([...ids, 'bad id']);
      expect(calls, hasLength(2));
      expect(calls.first.path, '/v1/star/status');
      expect(flags, hasLength(150));
      expect(flags['lc:7'], isTrue);
      expect(flags['lc:8'], isFalse);
      expect(flags.containsKey('bad id'), isFalse);
    });

    test('status also accepts the draft [ids] list', () {
      final s = StarStatus.fromJson(
        {
          'starred': ['a'],
        },
        ['a', 'b'],
      );
      expect(s.starred, {'a': true, 'b': false});
    });

    test(
      'top-week parses items, skips malformed ones, sorts by rank',
      () async {
        late Uri seen;
        final repo = _repo((req) async {
          seen = req.url;
          expect(req.headers['X-Nova-Key'], 'k123');
          expect(req.headers.containsKey('X-Nova-Device'), isFalse);
          return _json({
            'schemaVersion': 1,
            'week': '2026-11-28',
            'weekStart': '2026-11-27T20:30:00.000Z',
            'weekEnd': '2026-12-04T20:30:00.000Z',
            'timezone': 'Asia/Tehran',
            'generatedAt': '2026-11-29T19:00:00.000Z',
            'count': 3,
            'items': [
              {
                'rank': 2,
                'trackId': 'b',
                'title': 'B',
                'artist': 'Y',
                'stars': 3,
              },
              {'rank': 3, 'title': 'no id'},
              {
                'rank': 1,
                'trackId': 'a',
                'title': 'A',
                'artist': 'X',
                'stars': 9,
                'artwork': 'https://img.example/a.jpg',
                'source': 'ytm',
              },
            ],
          });
        });
        final w = await repo.topWeek(limit: 500);
        expect(seen.path, '/v1/top-week');
        expect(seen.queryParameters['limit'], '100');
        expect(seen.queryParameters['week'], 'current');
        expect(w.week, '2026-11-28');
        expect(w.weekStart, DateTime.utc(2026, 11, 27, 20, 30));
        expect(w.items.map((i) => i.trackId), ['a', 'b']);
        expect(w.items.first.artwork, 'https://img.example/a.jpg');
        expect(w.items.first.stars, 9);
      },
    );

    test(
      '429 device scope is the weekly limit, ip scope is rate limit',
      () async {
        var scope = 'device';
        final repo = _repo(
          (req) async => _json(
            {
              'error': 'weekly star limit reached',
              'scope': scope,
              'limit': 30,
              'retryAfter': 3600,
            },
            429,
            {'retry-after': '3600'},
          ),
        );
        final track = StarTrack.local(title: 'T', artist: 'A');
        await expectLater(
          repo.star(track),
          throwsA(
            isA<StarsException>()
                .having((e) => e.kind, 'kind', StarsErrorKind.weeklyLimit)
                .having((e) => e.limit, 'limit', 30)
                .having(
                  (e) => e.retryAfter,
                  'retryAfter',
                  const Duration(hours: 1),
                ),
          ),
        );
        scope = 'ip';
        await expectLater(
          repo.star(track),
          throwsA(
            isA<StarsException>().having(
              (e) => e.kind,
              'kind',
              StarsErrorKind.rateLimited,
            ),
          ),
        );
      },
    );

    test('maps 401, 400, 503 and network failures', () async {
      Future<StarsErrorKind> kindFor(MockClientHandler h) async {
        try {
          await _repo(h).topWeek();
        } on StarsException catch (e) {
          return e.kind;
        }
        fail('no error');
      }

      expect(
        await kindFor((_) async => _json({'error': 'bad key'}, 401)),
        StarsErrorKind.unauthorized,
      );
      expect(
        await kindFor((_) async => _json({'error': 'x'}, 400)),
        StarsErrorKind.badRequest,
      );
      expect(
        await kindFor((_) async => http.Response('down', 503)),
        StarsErrorKind.server,
      );
      expect(
        await kindFor((_) async => throw http.ClientException('offline')),
        StarsErrorKind.network,
      );
    });

    test('rejects track ids the Worker would refuse, without a request', () {
      var called = false;
      final repo = _repo((_) async {
        called = true;
        return _json({});
      });
      expect(repo.unstar('has space'), throwsA(isA<StarsException>()));
      expect(called, isFalse);
    });
  });

  group('track ids', () {
    test('local ids are stable across spelling variants and valid', () {
      final a = localTrackId(title: 'Hello (Official Video)', artist: 'Adele');
      final b = localTrackId(title: '  hello ', artist: 'ADELE');
      expect(a, b);
      expect(a, startsWith('lc:'));
      expect(kStarTrackIdPattern.hasMatch(a), isTrue);
      // Arabic and Persian letter forms are the same song.
      expect(
        localTrackId(title: 'يك', artist: 'كيان'),
        localTrackId(title: 'یک', artist: 'کیان'),
      );
      expect(
        localTrackId(title: 'Song', artist: 'A'),
        isNot(localTrackId(title: 'Song', artist: 'B')),
      );
    });

    test('titles are clipped to 200 characters', () {
      final t = StarTrack(trackId: 'x', title: 'a' * 300);
      expect((t.toJson()['title'] as String).length, 200);
    });
  });

  group('DeviceIdStore', () {
    test('generates a UUID v4 once and reuses it', () async {
      final mem = <String, dynamic>{};
      var writes = 0;
      DeviceIdStore store() => DeviceIdStore(
        read: (k) async => mem[k],
        write: (k, v) async {
          writes++;
          mem[k] = v;
        },
      );
      final s = store();
      final ids = await Future.wait([s.get(), s.get()]);
      expect(ids[0], ids[1]);
      expect(kUuidPattern.hasMatch(ids[0]), isTrue);
      expect(writes, 1);
      expect(await store().get(), ids[0], reason: 'persisted');
      expect(generateUuidV4(), isNot(generateUuidV4()));
    });
  });
}
