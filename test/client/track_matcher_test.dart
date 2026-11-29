import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/sources/track_matcher.dart';

ClientTrack yt(
  String title,
  String artist, {
  int? secs,
  String? id,
  bool video = false,
}) => ClientTrack(
  title: title,
  artists: [ClientArtistRef(artist)],
  duration: secs == null ? null : Duration(seconds: secs),
  ytVideoId:
      id ?? 'v${title.hashCode.abs()}'.padRight(11, 'x').substring(0, 11),
  isVideo: video,
  source: ClientSource.ytm,
);

ClientTrack sp(
  String title,
  String artist, {
  int? ms,
  String id = 'sp1',
  String? isrc,
}) => ClientTrack(
  title: title,
  artists: [ClientArtistRef(artist)],
  duration: ms == null ? null : Duration(milliseconds: ms),
  spotifyTrackId: id,
  isrc: isrc,
  source: ClientSource.spotify,
);

void main() {
  group('TrackNormalizer.parseTitle', () {
    test('strips brackets, feat. credits and packaging', () {
      expect(TrackNormalizer.title('Let Down (Remastered)'), 'let down');
      expect(TrackNormalizer.title('Song [Official Audio]'), 'song');
      expect(TrackNormalizer.title('Song feat. Someone'), 'song');
      expect(TrackNormalizer.title('Song ft. Someone Else'), 'song');
      expect(TrackNormalizer.title('Song (feat. X) - Remastered 2011'), 'song');
      expect(
        TrackNormalizer.title('Paniyon Sa (From "Satyamev Jayate")'),
        'paniyon sa',
      );
    });

    test('does not strip "with" inside a real title', () {
      expect(
        TrackNormalizer.title('Dancing with Myself'),
        'dancing with myself',
      );
    });

    test('collects version markers from brackets and suffixes', () {
      expect(TrackNormalizer.parseTitle('Song (Live)').versions, {'live'});
      expect(TrackNormalizer.parseTitle('Song - Acoustic').versions, {
        'acoustic',
      });
      expect(TrackNormalizer.parseTitle('Song (X Remix)').versions, {'remix'});
      expect(TrackNormalizer.parseTitle('Song (Sped Up)').versions, {'sped'});
      expect(TrackNormalizer.parseTitle('Song - Radio Edit').versions, isEmpty);
    });

    test('never erases the whole title', () {
      expect(TrackNormalizer.title('Live'), isNotEmpty);
    });

    test('folds Latin diacritics', () {
      expect(TrackNormalizer.title('Café Déjà Vu'), 'cafe deja vu');
    });
  });

  group('Persian titles', () {
    test('keeps Persian letters and lowercases Latin around them', () {
      expect(TrackNormalizer.title('سلام (Live)'), 'سلام');
      expect(TrackNormalizer.title('Ey Iran ای ایران'), 'ey iran ای ایران');
    });

    test('Arabic Yeh/Kaf fold to Persian forms', () {
      // ي (U+064A) / ك (U+0643) vs ی (U+06CC) / ک (U+06A9)
      expect(TrackNormalizer.title('كجايي'), TrackNormalizer.title('کجایی'));
    });

    test('ZWNJ and spacing differences compare equal on the compact key', () {
      final a = TrackNormalizer.parseTitle('می‌خواهمت'); // with ZWNJ
      final b = TrackNormalizer.parseTitle('میخواهمت');
      final c = TrackNormalizer.parseTitle('می خواهمت');
      expect(a.compact, b.compact);
      expect(b.compact, c.compact);
    });

    test('Persian/Arabic digits become ASCII, harakat removed', () {
      expect(TrackNormalizer.title('آهنگ ۲۰۲۴'), '2024');
      expect(TrackNormalizer.title('عِشق'), 'عشق');
    });

    test('Persian version words are versions', () {
      expect(TrackNormalizer.parseTitle('دلتنگی (ریمیکس)').versions, {'remix'});
      expect(TrackNormalizer.parseTitle('دلتنگی - اجرای زنده').versions, {
        'live',
      });
      expect(TrackNormalizer.parseTitle('دلتنگی (بی کلام)').versions, {
        'instrumental',
      });
    });

    test('Persian track matches Persian upload with feat. and brackets', () {
      final target = sp('چه حالی', 'محسن چاوشی', ms: 241000);
      final cands = [
        yt('چه حالی (ریمیکس)', 'محسن چاوشی', secs: 241, id: 'remix000001'),
        yt('چه حالي feat. سینا', 'محسن چاوشي', secs: 242, id: 'match000001'),
      ];
      expect(TrackScorer.best(target, cands)?.ytVideoId, 'match000001');
    });

    test('transliterated artist accepted only with exact title + runtime', () {
      final target = sp('خداحافظ', 'محسن یگانه', ms: 200000);
      final ok = yt('خداحافظ', 'Mohsen Yeganeh', secs: 201);
      final noRuntime = yt('خداحافظ', 'Mohsen Yeganeh');
      expect(TrackScorer.score(target, ok), isNotNull);
      expect(TrackScorer.score(target, noRuntime), isNull);
    });
  });

  group('TrackScorer', () {
    test('duration is an exact ±3 s window, not a bucket', () {
      final target = sp('Let Down', 'Radiohead', ms: 299000);
      expect(
        TrackScorer.score(target, yt('Let Down', 'Radiohead', secs: 302)),
        isNotNull,
      );
      expect(
        TrackScorer.score(target, yt('Let Down', 'Radiohead', secs: 296)),
        isNotNull,
      );
      expect(
        TrackScorer.score(target, yt('Let Down', 'Radiohead', secs: 303)),
        isNull,
      );
      // 2:59.9 vs 3:03 is 3.1 s apart even though both "round" near 3:00.
      final t2 = sp('X', 'Y', ms: 179900);
      expect(TrackScorer.score(t2, yt('X', 'Y', secs: 183)), isNull);
    });

    test('closer runtime scores higher', () {
      final target = sp('Let Down', 'Radiohead', ms: 299000);
      final exact = TrackScorer.score(
        target,
        yt('Let Down', 'Radiohead', secs: 299),
      )!;
      final off = TrackScorer.score(
        target,
        yt('Let Down', 'Radiohead', secs: 301),
      )!;
      expect(exact.total, greaterThan(off.total));
    });

    test('version mismatch is rejected both ways', () {
      final plain = sp('Creep', 'Radiohead', ms: 238000);
      final live = sp('Creep (Live)', 'Radiohead', ms: 238000, id: 'sp2');
      expect(
        TrackScorer.score(plain, yt('Creep (Live)', 'Radiohead', secs: 238)),
        isNull,
      );
      expect(
        TrackScorer.score(live, yt('Creep', 'Radiohead', secs: 238)),
        isNull,
      );
    });

    test('different artist with a different title is rejected', () {
      final target = sp('Let Down', 'Radiohead', ms: 299000);
      expect(
        TrackScorer.score(
          target,
          yt('Let Down Again', 'Atlantic Notes', secs: 299),
        ),
        isNull,
      );
    });

    test('ISRC equality wins outright', () {
      final target = sp('Anything', 'Anyone', ms: 1000, isrc: 'GBAYE9700123');
      final c = yt(
        'Totally different',
        'Someone',
        secs: 400,
      ).copyWith(isrc: 'gbaye9700123');
      final s = TrackScorer.score(target, c)!;
      expect(s.isrcMatch, isTrue);
      expect(s.total, greaterThan(1));
    });

    test('prefers the catalogue track over the music video', () {
      final target = sp('Let Down', 'Radiohead', ms: 299000);
      final cands = [
        yt('Let Down', 'Radiohead', secs: 299, id: 'video000001', video: true),
        yt('Let Down', 'Radiohead', secs: 300, id: 'audio000001'),
      ];
      expect(TrackScorer.best(target, cands)?.ytVideoId, 'audio000001');
    });

    test('ranking is stable for equal scores', () {
      final target = sp('Song', 'Artist', ms: 200000);
      final cands = [
        yt('Song', 'Artist', secs: 200, id: 'first000001'),
        yt('Song', 'Artist', secs: 200, id: 'second00001'),
      ];
      expect(TrackScorer.best(target, cands)?.ytVideoId, 'first000001');
    });
  });

  group('TrackMatcher', () {
    test('queries: ISRC first, then title+artist, then title', () {
      final t = sp('Song (feat. X) [Live]', 'Artist', isrc: 'USABC1234567');
      expect(TrackMatcher.queriesFor(t), [
        'USABC1234567',
        'Song live Artist',
        'Song live',
      ]);
    });

    test('matches via search, returns hybrid, and caches hits', () async {
      final calls = <String>[];
      final m = TrackMatcher(
        searchSongs: (q) async {
          calls.add(q);
          return [yt('Let Down', 'Radiohead', secs: 299, id: 'ZVgHPSyEIqk')];
        },
      );
      final target = sp('Let Down', 'Radiohead', ms: 299000, id: 'abc');
      final r = await m.match(target);
      expect(r?.ytVideoId, 'ZVgHPSyEIqk');
      expect(r?.spotifyTrackId, 'abc');
      expect(r?.source, ClientSource.hybrid);
      final again = await m.match(target);
      expect(again?.ytVideoId, 'ZVgHPSyEIqk');
      expect(calls, hasLength(1));
    });

    test('caches misses and tries every query once', () async {
      final calls = <String>[];
      final m = TrackMatcher(
        searchSongs: (q) async {
          calls.add(q);
          return [yt('Something else', 'Other', secs: 10)];
        },
      );
      final target = sp(
        'Let Down',
        'Radiohead',
        ms: 299000,
        isrc: 'GBAYE9700123',
      );
      expect(await m.match(target), isNull);
      expect(calls, hasLength(3));
      expect(await m.match(target), isNull);
      expect(calls, hasLength(3));
    });

    test('concurrent requests for one track share a search', () async {
      var n = 0;
      final m = TrackMatcher(
        searchSongs: (q) async {
          n++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return [yt('A', 'B', secs: 100, id: 'aaaaaaaaaaa')];
        },
      );
      final t = sp('A', 'B', ms: 100000);
      final r = await Future.wait([m.match(t), m.match(t)]);
      expect(r.map((e) => e?.ytVideoId), ['aaaaaaaaaaa', 'aaaaaaaaaaa']);
      expect(n, 1);
    });

    test('a failing query falls through to the next', () async {
      final m = TrackMatcher(
        searchSongs: (q) async {
          if (q.startsWith('US')) throw Exception('network');
          return [yt('A', 'B', secs: 100, id: 'aaaaaaaaaaa')];
        },
      );
      final t = sp('A', 'B', ms: 100000, isrc: 'USXXX0000001');
      expect((await m.match(t))?.ytVideoId, 'aaaaaaaaaaa');
    });
  });
}
