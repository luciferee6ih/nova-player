// Provider wiring tests with fake sources (no network).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/providers/client_providers.dart';
import 'package:nova_player/features/client/repositories/catalog_repository.dart';
import 'package:nova_player/features/client/services/connectivity_service.dart';
import 'package:nova_player/features/client/sources/track_matcher.dart';

ClientTrack ytTrack(String title, String id, {int secs = 200}) => ClientTrack(
  title: title,
  artists: const [ClientArtistRef('Artist')],
  duration: Duration(seconds: secs),
  ytVideoId: id,
  source: ClientSource.ytm,
);

ClientTrack spTrack(String title, String id, {int secs = 200}) => ClientTrack(
  title: title,
  artists: const [ClientArtistRef('Artist')],
  duration: Duration(seconds: secs),
  spotifyTrackId: id,
  source: ClientSource.spotify,
);

class FakeYtm implements YtmCatalogSource {
  /// Continuation pages by token (playlist paging tests).
  final pages = <String, ClientPlaylist>{};
  ClientPlaylist? firstPage;

  @override
  Future<ClientPlaylist> playlistContinuation(String token) async {
    final page = pages[token];
    if (page == null) throw Exception('no page $token');
    return page;
  }

  final searches = <String>[];
  final moodCalls = <ClientMood>[];
  bool failSearch = false;

  @override
  Future<ClientSearchResults> search(String q) async {
    searches.add(q);
    if (failSearch) throw Exception('innertube down');
    return ClientSearchResults(
      tracks: [
        ytTrack('$q one', 'yt000000001'),
        ytTrack('Shared', 'yt000000002'),
      ],
      albums: const [
        ClientAlbum(
          title: 'Album',
          source: ClientSource.ytm,
          ytBrowseId: 'MPRE1',
        ),
      ],
    );
  }

  @override
  Future<List<ClientTrack>> searchSongs(String q) async => const [];
  @override
  Future<List<String>> searchSuggestions(String i) async => ['$i suggestion'];
  @override
  Future<List<ClientSection>> home() async => const [
    ClientSection(title: 'Home shelf'),
  ];
  @override
  Future<List<ClientSection>> explore() async => const [];
  @override
  Future<List<ClientMood>> moodsAndGenres() async => const [
    ClientMood(title: 'Chill', browseId: 'FEmusic_moods_and_genres_category'),
  ];
  @override
  Future<List<ClientSection>> mood(ClientMood m) async {
    moodCalls.add(m);
    return [ClientSection(title: 'Mood ${m.title}')];
  }

  @override
  Future<List<ClientTrack>> radio(String v) async => [
    ytTrack('Next', 'nxt00000001'),
  ];
  @override
  Future<ClientAlbum> album(String id) => throw UnimplementedError();
  @override
  Future<ClientPlaylist> playlist(String id) async =>
      firstPage ?? (throw UnimplementedError());
  @override
  Future<ClientArtist> artist(String id) => throw UnimplementedError();
}

class FakeSpotify implements SpotifyCatalogSource {
  FakeSpotify({this.signedIn = true});
  bool signedIn;
  final searches = <String>[];
  @override
  bool get isEnabled => true;
  @override
  Future<bool> get isSignedIn async => signedIn;
  @override
  Future<List<ClientTrack>> searchTracks(String q, {int count = 20}) async {
    searches.add(q);
    return [spTrack('Shared', 'sp1'), spTrack('Only on Spotify', 'sp2')];
  }

  @override
  Future<List<ClientPlaylist>> userPlaylists() async => const [];
  @override
  Future<List<ClientTrack>> playlistTracks(String id) async => const [];
  @override
  Future<List<ClientTrack>> likedSongs() async => const [];
}

ProviderContainer makeContainer({
  required FakeYtm ytm,
  FakeSpotify? spotify,
  NetworkKind network = NetworkKind.wifi,
  Duration debounce = const Duration(milliseconds: 30),
}) {
  final c = ProviderContainer(
    overrides: [
      ytmCatalogSourceProvider.overrideWithValue(ytm),
      spotifyCatalogSourceProvider.overrideWithValue(spotify),
      connectivityServiceProvider.overrideWithValue(
        StaticConnectivityService(network),
      ),
      searchDebounceProvider.overrideWithValue(debounce),
      suggestionsDebounceProvider.overrideWithValue(Duration.zero),
      trackMatcherProvider.overrideWithValue(
        TrackMatcher(searchSongs: (_) async => const []),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> settle(ProviderContainer c) async {
  // Let the connectivity stream emit.
  c.listen(networkKindProvider, (_, _) {});
  await c.read(networkKindProvider.future);
}

void main() {
  group('playlist paging', () {
    ClientTrack t(String id) => ytTrack('T$id', 'vid$id');
    ClientPlaylist page(List<String> ids, {String? next}) => ClientPlaylist(
      title: 'P',
      tracks: [for (final id in ids) t(id)],
      continuation: next,
      source: ClientSource.ytm,
    );
    CatalogRepository repoFor(FakeYtm ytm) => CatalogRepository(
      ytm: ytm,
      matcher: TrackMatcher(searchSongs: (_) async => const []),
    );

    test('follows every page and drops rows repeated across pages', () async {
      final ytm = FakeYtm()
        ..firstPage = page(['1', '2'], next: 'p2')
        ..pages['p2'] = page(['2', '3'], next: 'p3')
        ..pages['p3'] = page(['4']);
      final all = await repoFor(ytm).playlistAllTracks('VLx');
      expect(all.map((t) => t.ytVideoId), ['vid1', 'vid2', 'vid3', 'vid4']);
    });

    test('a failing later page keeps what was loaded', () async {
      final ytm = FakeYtm()..firstPage = page(['1', '2'], next: 'missing');
      final all = await repoFor(ytm).playlistAllTracks('VLx');
      expect(all, hasLength(2));
    });

    test('stops when the page is closed (cancelled)', () async {
      final ytm = FakeYtm()
        ..firstPage = page(['1'], next: 'p2')
        ..pages['p2'] = page(['2'], next: 'p3')
        ..pages['p3'] = page(['3']);
      final all = await repoFor(
        ytm,
      ).playlistAllTracks('VLx', cancelled: () => true);
      expect(all.map((t) => t.ytVideoId), ['vid1']);
    });

    test(
      'a token that repeats or a page with nothing new ends paging',
      () async {
        final ytm = FakeYtm()
          ..firstPage = page(['1'], next: 'loop')
          ..pages['loop'] = page(['1'], next: 'loop');
        final all = await repoFor(ytm).playlistAllTracks('VLx');
        expect(all, hasLength(1));
      },
    );

    test('caps very long playlists', () async {
      final ytm = FakeYtm()
        ..firstPage = page([for (var i = 0; i < 100; i++) '$i'], next: 'p2')
        ..pages['p2'] = page([for (var i = 100; i < 200; i++) '$i']);
      final all = await repoFor(ytm).playlistAllTracks('VLx', maxTracks: 150);
      expect(all, hasLength(150));
    });
  });

  test('search is debounced: rapid typing triggers one request', () async {
    final ytm = FakeYtm();
    final c = makeContainer(ytm: ytm);
    await settle(c);
    c.listen(searchResultsProvider, (_, _) {});
    c.read(searchQueryProvider.notifier).set('r');
    c.read(searchQueryProvider.notifier).set('ra');
    c.read(searchQueryProvider.notifier).set('rad');
    final r = await c.read(searchResultsProvider.future);
    expect(ytm.searches, ['rad']);
    expect(r.tracks.first.title, 'rad one');
  });

  test('empty query returns empty results without a request', () async {
    final ytm = FakeYtm();
    final c = makeContainer(ytm: ytm);
    await settle(c);
    final r = await c.read(searchResultsProvider.future);
    expect(r.isEmpty, isTrue);
    expect(ytm.searches, isEmpty);
  });

  test('merges both sources and filters by source', () async {
    final ytm = FakeYtm();
    final sp = FakeSpotify();
    final c = makeContainer(ytm: ytm, spotify: sp);
    await settle(c);
    c.listen(searchResultsProvider, (_, _) {});
    c.read(searchQueryProvider.notifier).set('q');
    var r = await c.read(searchResultsProvider.future);
    // "Shared" appears once, as a hybrid.
    expect(r.tracks.where((t) => t.title == 'Shared'), hasLength(1));
    final shared = r.tracks.firstWhere((t) => t.title == 'Shared');
    expect(shared.source, ClientSource.hybrid);
    expect(r.tracks.map((t) => t.title), contains('Only on Spotify'));

    c.read(sourceFilterProvider.notifier).set(SourceFilter.youtube);
    r = await c.read(searchResultsProvider.future);
    expect(r.tracks.any((t) => t.source == ClientSource.spotify), isFalse);
    expect(r.albums, isNotEmpty);

    c.read(sourceFilterProvider.notifier).set(SourceFilter.spotify);
    r = await c.read(searchResultsProvider.future);
    expect(r.tracks.any((t) => t.source == ClientSource.ytm), isFalse);
    expect(r.albums, isEmpty);
  });

  test('Spotify signed out ⇒ YouTube-only, no Spotify request', () async {
    final ytm = FakeYtm();
    final sp = FakeSpotify(signedIn: false);
    final c = makeContainer(ytm: ytm, spotify: sp);
    await settle(c);
    c.listen(searchResultsProvider, (_, _) {});
    c.read(searchQueryProvider.notifier).set('q');
    final r = await c.read(searchResultsProvider.future);
    expect(sp.searches, isEmpty);
    expect(r.tracks, isNotEmpty);
    expect(await c.read(spotifyAvailableProvider.future), isFalse);
  });

  test(
    'no Spotify client (no SPOTIFY_CLIENT_ID) degrades gracefully',
    () async {
      final ytm = FakeYtm();
      final c = makeContainer(ytm: ytm, spotify: null);
      await settle(c);
      expect(await c.read(spotifyAvailableProvider.future), isFalse);
      expect(
        await c.read(catalogRepositoryProvider).spotifyPlaylists(),
        isEmpty,
      );
    },
  );

  test('one source failing does not fail search', () async {
    final ytm = FakeYtm()..failSearch = true;
    final c = makeContainer(ytm: ytm, spotify: FakeSpotify());
    await settle(c);
    c.listen(searchResultsProvider, (_, _) {});
    c.read(searchQueryProvider.notifier).set('q');
    final r = await c.read(searchResultsProvider.future);
    expect(r.tracks.map((t) => t.spotifyTrackId), ['sp1', 'sp2']);
  });

  test('offline: feed and search report ClientOfflineException', () async {
    final ytm = FakeYtm();
    final c = makeContainer(ytm: ytm, network: NetworkKind.none);
    await settle(c);
    expect(c.read(clientOfflineProvider), isTrue);
    c.listen(feedProvider, (_, _) {});
    await expectLater(
      c.read(feedProvider.future),
      throwsA(isA<ClientOfflineException>()),
    );
    c.listen(searchResultsProvider, (_, _) {});
    c.read(searchQueryProvider.notifier).set('q');
    await expectLater(
      c.read(searchResultsProvider.future),
      throwsA(isA<ClientOfflineException>()),
    );
    expect(ytm.searches, isEmpty);
    expect(await c.read(searchSuggestionsProvider.future), isEmpty);
  });

  test('feed follows the mood filter', () async {
    final ytm = FakeYtm();
    final c = makeContainer(ytm: ytm);
    await settle(c);
    c.listen(feedProvider, (_, _) {});
    expect((await c.read(feedProvider.future)).single.title, 'Home shelf');
    final moods = await c.read(moodsProvider.future);
    c.read(moodFilterProvider.notifier).select(moods.first);
    expect((await c.read(feedProvider.future)).single.title, 'Mood Chill');
    c.read(moodFilterProvider.notifier).clear();
    expect((await c.read(feedProvider.future)).single.title, 'Home shelf');
  });

  test('suggestions and audio quality per network', () async {
    final ytm = FakeYtm();
    final c = makeContainer(ytm: ytm, network: NetworkKind.mobile);
    await settle(c);
    c.listen(searchSuggestionsProvider, (_, _) {});
    c.read(searchQueryProvider.notifier).set('rad');
    expect(await c.read(searchSuggestionsProvider.future), ['rad suggestion']);
    expect(c.read(currentAudioQualityProvider), AudioQuality.medium);
    c.read(audioQualityPrefsProvider.notifier).setMobile(AudioQuality.low);
    expect(c.read(currentAudioQualityProvider), AudioQuality.low);
  });

  test('radio from a playable seed', () async {
    final ytm = FakeYtm();
    final c = makeContainer(ytm: ytm);
    final q = await c
        .read(catalogRepositoryProvider)
        .radio(ytTrack('Seed', 'seed0000001'));
    expect(q.single.ytVideoId, 'nxt00000001');
  });
}
