import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/repositories/lru_cache.dart';
import 'package:nova_player/features/client/repositories/stream_repository.dart';
import 'package:nova_player/features/client/repositories/track_dedupe.dart';
import 'package:nova_player/features/client/sources/ytm_stream_resolver.dart';

ClientTrack t(
  String title,
  String artist, {
  int? secs,
  String? yt,
  String? sp,
  String? isrc,
  bool video = false,
}) => ClientTrack(
  title: title,
  artists: [ClientArtistRef(artist)],
  duration: secs == null ? null : Duration(seconds: secs),
  ytVideoId: yt,
  spotifyTrackId: sp,
  isrc: isrc,
  isVideo: video,
  source: sp != null && yt != null
      ? ClientSource.hybrid
      : sp != null
      ? ClientSource.spotify
      : ClientSource.ytm,
);

class FakeResolver implements AudioStreamResolver {
  FakeResolver(this.expiry);
  DateTime Function() expiry;
  final calls = <String>[];
  @override
  Future<ResolvedStream> resolve(String videoId, AudioQuality quality) async {
    calls.add('$videoId|${quality.name}');
    return ResolvedStream(
      videoId: videoId,
      url: Uri.parse('https://example.invalid/$videoId?n=${calls.length}'),
      expiresAt: expiry(),
    );
  }

  @override
  void close() {}
}

void main() {
  group('dedupe', () {
    test('merges Spotify and YouTube copies of one recording into hybrid', () {
      final out = dedupeTracks([
        t('Let Down', 'Radiohead', secs: 299, yt: 'ZVgHPSyEIqk'),
        t(
          'Let Down - Remastered',
          'Radiohead',
          secs: 300,
          sp: 'sp1',
          isrc: 'GBAYE9700123',
        ),
      ]);
      expect(out, hasLength(1));
      expect(out.single.source, ClientSource.hybrid);
      expect(out.single.ytVideoId, 'ZVgHPSyEIqk');
      expect(out.single.spotifyTrackId, 'sp1');
      expect(out.single.isrc, 'GBAYE9700123');
      // Spotify metadata wins.
      expect(out.single.title, 'Let Down - Remastered');
    });

    test('ISRC dedupes even when titles differ', () {
      final out = dedupeTracks([
        t('Song', 'A', sp: 'x', isrc: 'USAAA0000001'),
        t('Song (2015 Remaster)', 'A feat. B', sp: 'y', isrc: 'usaaa0000001'),
      ]);
      expect(out, hasLength(1));
    });

    test('different ISRCs never merge', () {
      final out = dedupeTracks([
        t('Song', 'A', secs: 200, sp: 'x', isrc: 'USAAA0000001'),
        t('Song', 'A', secs: 200, sp: 'y', isrc: 'USAAA0000002'),
      ]);
      expect(out, hasLength(2));
    });

    test('runtime beyond ±3 s keeps tracks apart', () {
      final out = dedupeTracks([
        t('Song', 'A', secs: 200, yt: 'aaaaaaaaaaa'),
        t('Song', 'A', secs: 204, sp: 'x'),
      ]);
      expect(out, hasLength(2));
    });

    test('live and studio versions stay separate', () {
      final out = dedupeTracks([
        t('Creep', 'Radiohead', secs: 238, yt: 'aaaaaaaaaaa'),
        t('Creep (Live)', 'Radiohead', secs: 238, sp: 'x'),
      ]);
      expect(out, hasLength(2));
    });

    test('same videoId twice collapses, keeps first-seen order', () {
      final out = dedupeTracks([
        t('A', 'X', yt: 'aaaaaaaaaaa'),
        t('B', 'Y', yt: 'bbbbbbbbbbb'),
        t('A', 'X', yt: 'aaaaaaaaaaa'),
      ]);
      expect(out.map((e) => e.ytVideoId), ['aaaaaaaaaaa', 'bbbbbbbbbbb']);
    });

    test('Persian duplicates with Arabic letters/ZWNJ merge', () {
      final out = dedupeTracks([
        t('می‌خواهمت', 'شادمهر', secs: 210, yt: 'aaaaaaaaaaa'),
        t('ميخواهمت', 'شادمهر', secs: 211, sp: 'x'),
      ]);
      expect(out, hasLength(1));
      expect(out.single.source, ClientSource.hybrid);
    });

    test('catalogue videoId preferred over a music video on merge', () {
      final out = dedupeTracks([
        t('Song', 'A', secs: 200, yt: 'video000001', video: true),
        t('Song', 'A', secs: 200, yt: 'audio000001'),
      ]);
      // Different videoIds of the same recording merge on the fuzzy key.
      expect(out, hasLength(1));
      expect(out.single.ytVideoId, 'audio000001');
      expect(out.single.isVideo, isFalse);
    });

    test('runs in an isolate with the same result', () async {
      final input = [
        for (var i = 0; i < 300; i++)
          t(
            'Track ${i % 150}',
            'Artist',
            secs: 180,
            yt: 'id${(i % 150).toString().padLeft(9, '0')}',
          ),
      ];
      final out = await dedupeTracksInIsolate(input);
      expect(out, hasLength(150));
      expect(out, dedupeTracks(input));
    });
  });

  group('LruCache', () {
    test('evicts least recently used and refreshes on read', () {
      final c = LruCache<String, int>(2);
      c.put('a', 1);
      c.put('b', 2);
      expect(c.get('a'), 1); // a is now most recent
      c.put('c', 3); // evicts b
      expect(c.containsKey('b'), isFalse);
      expect(c.get('a'), 1);
      expect(c.get('c'), 3);
      expect(c.length, 2);
    });
  });

  group('stream expiry and selection', () {
    test('reads expire= from googlevideo URLs', () {
      final u = Uri.parse(
        'https://rr1---sn.googlevideo.com/videoplayback?expire=1767225600&itag=251',
      );
      expect(
        streamExpiry(u),
        DateTime.fromMillisecondsSinceEpoch(1767225600000, isUtc: true),
      );
      final now = DateTime(2026, 1, 1);
      expect(
        streamExpiry(Uri.parse('https://x.invalid/a'), now: now),
        now.add(const Duration(hours: 1)),
      );
    });

    test('isExpired honours the safety margin', () {
      final now = DateTime(2026, 1, 1, 12);
      final s = ResolvedStream(
        videoId: 'v',
        url: Uri.parse('https://x.invalid'),
        expiresAt: now.add(const Duration(minutes: 4)),
      );
      expect(s.isExpired(now: now), isTrue); // inside 5 min margin
      expect(s.isExpired(now: now, margin: Duration.zero), isFalse);
    });

    AudioCandidate c(int kbps, String mime, {bool def = true}) =>
        AudioCandidate(
          url: Uri.parse('https://x.invalid/$kbps$mime'),
          bitrate: kbps * 1000,
          mimeType: mime,
          isDefaultTrack: def,
        );

    test('pickAudioStream by quality', () {
      final list = [
        c(48, 'audio/webm'),
        c(70, 'audio/webm'),
        c(130, 'audio/mp4'),
        c(160, 'audio/webm'),
        c(256, 'audio/webm', def: false), // dubbed track, ignored
      ];
      expect(pickAudioStream(list, AudioQuality.high)!.bitrate, 160000);
      expect(pickAudioStream(list, AudioQuality.medium)!.bitrate, 130000);
      expect(pickAudioStream(list, AudioQuality.low)!.bitrate, 48000);
      expect(pickAudioStream([], AudioQuality.high), isNull);
    });

    test('equal bitrate prefers mp4', () {
      final pick = pickAudioStream([
        c(128, 'audio/webm'),
        c(128, 'audio/mp4'),
      ], AudioQuality.high);
      expect(pick!.mimeType, 'audio/mp4');
    });

    test('quality per network', () {
      const p = AudioQualityPrefs(
        wifi: AudioQuality.high,
        mobile: AudioQuality.low,
      );
      expect(p.forNetwork(NetworkKind.wifi), AudioQuality.high);
      expect(p.forNetwork(NetworkKind.mobile), AudioQuality.low);
    });
  });

  group('StreamRepository', () {
    test('caches until expiry, then re-resolves', () async {
      var now = DateTime(2026, 1, 1, 12);
      final r = FakeResolver(() => now.add(const Duration(hours: 6)));
      final repo = StreamRepository(resolver: r, clock: () => now);
      final a = await repo.resolve('vid', AudioQuality.high);
      final b = await repo.resolve('vid', AudioQuality.high);
      expect(identical(a, b), isTrue);
      expect(r.calls, hasLength(1));
      now = now.add(const Duration(hours: 6));
      final c = await repo.resolve('vid', AudioQuality.high);
      expect(c.url, isNot(a.url));
      expect(r.calls, hasLength(2));
    });

    test('quality is part of the cache key', () async {
      final r = FakeResolver(
        () => DateTime.now().add(const Duration(hours: 6)),
      );
      final repo = StreamRepository(resolver: r);
      await repo.resolve('vid', AudioQuality.high);
      await repo.resolve('vid', AudioQuality.low);
      expect(r.calls, ['vid|high', 'vid|low']);
    });

    test('concurrent resolves share one request', () async {
      final r = FakeResolver(
        () => DateTime.now().add(const Duration(hours: 6)),
      );
      final repo = StreamRepository(resolver: r);
      await Future.wait([
        repo.resolve('vid', AudioQuality.high),
        repo.resolve('vid', AudioQuality.high),
      ]);
      expect(r.calls, hasLength(1));
    });

    test('403 re-resolves once and retries', () async {
      final r = FakeResolver(
        () => DateTime.now().add(const Duration(hours: 6)),
      );
      final repo = StreamRepository(resolver: r);
      final seen = <Uri>[];
      final result = await repo.withStream('vid', AudioQuality.high, (s) async {
        seen.add(s.url);
        if (seen.length == 1) throw StreamHttpException(403);
        return 'played';
      });
      expect(result, 'played');
      expect(seen, hasLength(2));
      expect(seen[0], isNot(seen[1]));
      expect(r.calls, hasLength(2));
    });

    test('non-URL errors are not retried', () async {
      final r = FakeResolver(
        () => DateTime.now().add(const Duration(hours: 6)),
      );
      final repo = StreamRepository(resolver: r);
      expect(
        repo.withStream('vid', AudioQuality.high, (s) async {
          throw StreamHttpException(500);
        }),
        throwsA(isA<StreamHttpException>()),
      );
    });

    test('LRU bounds the cache', () async {
      final r = FakeResolver(
        () => DateTime.now().add(const Duration(hours: 6)),
      );
      final repo = StreamRepository(resolver: r, cacheSize: 2);
      await repo.resolve('a', AudioQuality.high);
      await repo.resolve('b', AudioQuality.high);
      await repo.resolve('c', AudioQuality.high);
      expect(repo.cachedCount, 2);
      await repo.resolve('a', AudioQuality.high);
      expect(r.calls.where((c) => c.startsWith('a|')), hasLength(2));
    });

    test('Spotify-only track without a matcher is not playable', () async {
      final r = FakeResolver(
        () => DateTime.now().add(const Duration(hours: 6)),
      );
      final repo = StreamRepository(resolver: r);
      expect(
        repo.resolveTrack(t('A', 'B', sp: 'x'), AudioQuality.high),
        throwsA(isA<TrackNotPlayable>()),
      );
    });
  });
}
