import 'dart:async';

// v2: pill bar settings, trending parsing, Top-of-the-week tracks and the
// online queue (stream URLs resolved lazily and refreshed when stale).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/playback/client_playback.dart';
import 'package:nova_player/features/client/providers/client_providers.dart';
import 'package:nova_player/features/client/repositories/stream_repository.dart';
import 'package:nova_player/features/client/sources/ytm_stream_resolver.dart';
import 'package:nova_player/features/client/trending/trending_repository.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/features/stars/data/star_models.dart';

class _Resolver implements AudioStreamResolver {
  final List<String> calls = [];
  int _n = 0;

  /// Videos whose resolution waits for this (slow network).
  final Map<String, Future<void>> gates = {};

  @override
  Future<ResolvedStream> resolve(String videoId, AudioQuality quality) async {
    calls.add(videoId);
    final gate = gates[videoId];
    if (gate != null) await gate;
    _n++;
    return ResolvedStream(
      videoId: videoId,
      url: Uri.parse('https://media.test/$videoId?n=$_n'),
      expiresAt: DateTime.now().add(const Duration(hours: 6)),
    );
  }

  @override
  void close() {}
}

class _RecordingPlayback extends Playback {
  List<Song>? queue;
  int? start;

  @override
  PlaybackState build() => PlaybackState();

  @override
  void setPlaylist(
    List<Song> songs, {
    int initialIndex = 0,
    bool continueCurrent = false,
    int? sourcePlaylistId,
  }) {
    queue = songs;
    start = initialIndex;
  }
}

ClientTrack _yt(String id, String title) => ClientTrack(
  title: title,
  artists: [ClientArtistRef('Artist $id')],
  ytVideoId: id,
  source: ClientSource.ytm,
);

void main() {
  group('navbar settings', () {
    test('glass is replaced by the pill while effects are reduced', () {
      const glass = NovaFeatureSettings(
        navbarStyle: NavbarStyle.floatingGlass,
        reduceEffects: true,
      );
      expect(glass.effectiveNavbarStyle, NavbarStyle.pill);
      expect(
        glass.copyWith(reduceEffects: false).effectiveNavbarStyle,
        NavbarStyle.floatingGlass,
      );
      expect(
        const NovaFeatureSettings(
          navbarStyle: NavbarStyle.classic,
          reduceEffects: true,
        ).effectiveNavbarStyle,
        NavbarStyle.classic,
      );
    });

    test(
      'older stored bar choices do not carry over to 1.4 (Liquid Glass)',
      () {
        final s = NovaFeatureSettings.fromJson({
          'navbarStyle': 'floatingGlass',
        });
        expect(s.navbarStyle, NavbarStyle.liquid);
        expect(
          NovaFeatureSettings.fromJson({'navbarStyleV2': 'pill'}).navbarStyle,
          NavbarStyle.liquid,
        );
        expect(
          NovaFeatureSettings.fromJson(
            const NovaFeatureSettings(navbarStyle: NavbarStyle.pill).toJson(),
          ).navbarStyle,
          NavbarStyle.pill,
        );
        expect(s.playerDesign, PlayerDesign.v2);
        final classic = NovaFeatureSettings.fromJson(
          const NovaFeatureSettings(
            playerDesign: PlayerDesign.classic,
          ).toJson(),
        );
        expect(classic.playerDesign, PlayerDesign.classic);
      },
    );
  });

  test('trending list: sorted by rank, malformed rows skipped', () {
    final list = TrendingList.parse(
      '{"items":[{"rank":2,"title":"B","artist":"y","artwork":"http://x"},'
      '{"rank":1,"title":"آهنگ","artist":"خواننده",'
      '"artwork":"https://img/a.jpg"},{"rank":3},"junk"]}',
      TrendingRegion.iran,
    );
    expect(list.items.map((i) => i.title), ['آهنگ', 'B']);
    expect(list.items.first.artwork, 'https://img/a.jpg');
    expect(list.items.last.artwork, isNull); // Only https artwork.
  });

  test('Top of the week: yt: rows stream directly, lc: rows need a match', () {
    const yt = TopWeekItem(
      rank: 1,
      trackId: 'yt:abc123',
      title: 'Song',
      artist: 'Artist',
      stars: 3,
    );
    final t = trackForTopWeek(yt);
    expect(t.ytVideoId, 'abc123');
    expect(t.isPlayable, isTrue);

    final lc = TopWeekItem(
      rank: 2,
      trackId: localTrackId(title: 'آهنگ', artist: 'خواننده'),
      title: 'آهنگ',
      artist: 'خواننده',
      stars: 2,
    );
    expect(trackForTopWeek(lc).isPlayable, isFalse);
    expect(trackForTopWeek(lc).primaryArtist, 'خواننده');
  });

  group('online queue', () {
    late _Resolver resolver;
    late ProviderContainer container;
    late _RecordingPlayback playback;

    setUp(() {
      resolver = _Resolver();
      playback = _RecordingPlayback();
      container = ProviderContainer(
        overrides: [
          streamRepositoryProvider.overrideWithValue(
            StreamRepository(resolver: resolver),
          ),
          networkKindProvider.overrideWith(
            (ref) => Stream.value(NetworkKind.wifi),
          ),
          clientOfflineProvider.overrideWithValue(false),
          playbackProvider.overrideWith(() => playback),
        ],
      );
      addTearDown(() {
        container.dispose();
        OnlineStreamHook.refresher = null;
      });
    });

    test('resolves only the tapped track; the rest resolve before they '
        'play', () async {
      final tracks = [_yt('a', 'A'), _yt('b', 'B'), _yt('c', 'C')];
      final result = await container
          .read(clientPlaybackProvider)
          .playTracks(tracks, 1);
      expect(result, ClientPlayResult.played);
      expect(resolver.calls, ['b']);
      final queue = playback.queue!;
      expect(playback.start, 1);
      expect(queue.map(OnlineStreamHook.videoIdOf), ['a', 'b', 'c']);
      expect(queue[1].path, startsWith('https://media.test/b'));
      expect(queue[0].path, OnlineStreamHook.pendingPath('a'));

      // The player asks for a URL right before a queued song loads.
      expect(await OnlineStreamHook.ensureFresh(queue[0]), isTrue);
      expect(queue[0].path, startsWith('https://media.test/a'));

      // A dead URL (403) is fetched again with force.
      final before = queue[1].path;
      expect(await OnlineStreamHook.ensureFresh(queue[1], force: true), isTrue);
      expect(queue[1].path, isNot(before));
    });

    test(
      'a slow earlier tap never replaces a newer one (wrong song bug)',
      () async {
        final slow = Completer<void>();
        resolver.gates['a'] = slow.future;
        final client = container.read(clientPlaybackProvider);
        final first = client.playTracks([_yt('a', 'A'), _yt('b', 'B')], 0);
        // The user taps another row while A is still resolving.
        final second = await client.playTracks([
          _yt('c', 'C'),
          _yt('d', 'D'),
        ], 0);
        expect(second, ClientPlayResult.played);
        slow.complete();
        expect(await first, ClientPlayResult.superseded);
        // The queue is the newer one.
        expect(playback.queue!.map(OnlineStreamHook.videoIdOf), ['c', 'd']);
      },
    );

    test('local Top-of-the-week entries stay local files', () async {
      final local = Song()
        ..path = '/music/a.mp3'
        ..title = 'A'
        ..dateAdded = DateTime(2026);
      final result = await container.read(clientPlaybackProvider).play([
        ClientQueueEntry.local(local),
        ClientQueueEntry.online(_yt('z', 'Z')),
      ], 0);
      expect(result, ClientPlayResult.played);
      expect(resolver.calls, isEmpty);
      expect(playback.queue!.first, same(local));
      expect(OnlineStreamHook.isOnline(local), isFalse);
    });

    test('offline: nothing is queued', () async {
      final offline = ProviderContainer(
        overrides: [
          streamRepositoryProvider.overrideWithValue(
            StreamRepository(resolver: resolver),
          ),
          clientOfflineProvider.overrideWithValue(true),
          playbackProvider.overrideWith(_RecordingPlayback.new),
        ],
      );
      addTearDown(offline.dispose);
      final result = await offline.read(clientPlaybackProvider).playTracks([
        _yt('a', 'A'),
      ], 0);
      expect(result, ClientPlayResult.offline);
    });
  });

  test('a failing refresher reports the song as not playable', () async {
    final song = Song()
      ..path = OnlineStreamHook.pendingPath('x')
      ..title = 'X'
      ..dateAdded = DateTime(2026);
    OnlineStreamHook.mark(song, 'x');
    OnlineStreamHook.refresher = (s, {force = false}) async =>
        throw StateError('no stream');
    addTearDown(() => OnlineStreamHook.refresher = null);
    expect(await OnlineStreamHook.ensureFresh(song), isFalse);
  });
}
