import 'dart:async';

import '../data/models/client_models.dart';
import '../sources/spotify_client.dart';
import '../sources/track_matcher.dart';
import '../sources/ytm_client.dart';
import 'track_dedupe.dart';

/// Read-only operations the catalog needs from YouTube Music. [YtmClient]
/// implements it; tests pass a fake.
abstract interface class YtmCatalogSource {
  Future<ClientSearchResults> search(String query);
  Future<List<ClientTrack>> searchSongs(String query);
  Future<List<String>> searchSuggestions(String input);
  Future<List<ClientSection>> home();
  Future<List<ClientSection>> explore();
  Future<List<ClientMood>> moodsAndGenres();
  Future<List<ClientSection>> mood(ClientMood mood);
  Future<List<ClientTrack>> radio(String videoId);
  Future<ClientAlbum> album(String browseId);
  Future<ClientPlaylist> playlist(String browseId);

  /// The next page of a playlist's tracks ([ClientPlaylist.continuation]).
  Future<ClientPlaylist> playlistContinuation(String token);
  Future<ClientArtist> artist(String browseId);
}

/// Read-only operations the catalog needs from Spotify.
abstract interface class SpotifyCatalogSource {
  bool get isEnabled;
  Future<bool> get isSignedIn;
  Future<List<ClientTrack>> searchTracks(String query, {int count});
  Future<List<ClientPlaylist>> userPlaylists();
  Future<List<ClientTrack>> playlistTracks(String playlistId);
  Future<List<ClientTrack>> likedSongs();
}

/// Adapts [YtmClient] to [YtmCatalogSource].
class YtmClientSource implements YtmCatalogSource {
  YtmClientSource(this.client);
  final YtmClient client;
  @override
  Future<ClientSearchResults> search(String q) => client.search(q);
  @override
  Future<List<ClientTrack>> searchSongs(String q) => client.searchSongs(q);
  @override
  Future<List<String>> searchSuggestions(String i) =>
      client.searchSuggestions(i);
  @override
  Future<List<ClientSection>> home() => client.home();
  @override
  Future<List<ClientSection>> explore() => client.explore();
  @override
  Future<List<ClientMood>> moodsAndGenres() => client.moodsAndGenres();
  @override
  Future<List<ClientSection>> mood(ClientMood m) => client.mood(m);
  @override
  Future<List<ClientTrack>> radio(String v) => client.radio(v);
  @override
  Future<ClientAlbum> album(String id) => client.album(id);
  @override
  Future<ClientPlaylist> playlist(String id) => client.playlist(id);
  @override
  Future<ClientPlaylist> playlistContinuation(String token) =>
      client.playlistContinuation(token);
  @override
  Future<ClientArtist> artist(String id) => client.artist(id);
}

/// Adapts [SpotifyClient] to [SpotifyCatalogSource].
class SpotifyClientSource implements SpotifyCatalogSource {
  SpotifyClientSource(this.client);
  final SpotifyClient client;
  @override
  bool get isEnabled => client.isEnabled;
  @override
  Future<bool> get isSignedIn => client.isSignedIn;
  @override
  Future<List<ClientTrack>> searchTracks(String q, {int count = 20}) =>
      client.searchTracks(q, count: count);
  @override
  Future<List<ClientPlaylist>> userPlaylists() => client.userPlaylists();
  @override
  Future<List<ClientTrack>> playlistTracks(String id) =>
      client.playlistTracks(id);
  @override
  Future<List<ClientTrack>> likedSongs() => client.likedSongs();
}

/// Merges YouTube Music and Spotify into one catalogue.
///
/// Failure of one source never fails the other: a Spotify error (not signed
/// in, 403 in Development Mode, network) just means YouTube-only results.
class CatalogRepository {
  CatalogRepository({required this.ytm, this.spotify, required this.matcher});

  final YtmCatalogSource ytm;
  final SpotifyCatalogSource? spotify;
  final TrackMatcher matcher;

  Future<bool> get spotifyAvailable async {
    final s = spotify;
    if (s == null || !s.isEnabled) return false;
    try {
      return await s.isSignedIn;
    } catch (_) {
      return false;
    }
  }

  /// Search across the sources [filter] allows. Tracks from both sources are
  /// merged and deduplicated (in an isolate); albums, artists and playlists
  /// come from YouTube Music only.
  Future<ClientSearchResults> search(
    String query, {
    SourceFilter filter = SourceFilter.all,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return ClientSearchResults.empty;
    final wantYt = filter != SourceFilter.spotify;
    final wantSp = filter != SourceFilter.youtube && await spotifyAvailable;

    final ytFuture = wantYt
        ? _safe(() => ytm.search(q), ClientSearchResults.empty)
        : Future.value(ClientSearchResults.empty);
    final ytSongsFuture = wantYt
        ? _safe(() => ytm.searchSongs(q), const <ClientTrack>[])
        : Future.value(const <ClientTrack>[]);
    final spFuture = wantSp
        ? _safe(() => spotify!.searchTracks(q), const <ClientTrack>[])
        : Future.value(const <ClientTrack>[]);

    final yt = await ytFuture;
    final ytSongs = await ytSongsFuture;
    final sp = await spFuture;

    final merged = await dedupeTracksInIsolate([
      // Spotify first: its metadata wins on merge and its order leads when
      // the user asked for Spotify.
      if (filter == SourceFilter.spotify) ...sp,
      ...yt.tracks,
      ...ytSongs,
      if (filter != SourceFilter.spotify) ...sp,
    ]);
    return ClientSearchResults(
      tracks: merged.where((t) => filter.allows(t.source)).toList(),
      albums: wantYt ? yt.albums : const [],
      artists: wantYt ? yt.artists : const [],
      playlists: wantYt ? yt.playlists : const [],
    );
  }

  Future<List<String>> suggestions(String input) =>
      _safe(() => ytm.searchSuggestions(input), const <String>[]);

  Future<List<ClientSection>> home() => ytm.home();
  Future<List<ClientSection>> explore() => ytm.explore();
  Future<List<ClientMood>> moods() => ytm.moodsAndGenres();
  Future<List<ClientSection>> mood(ClientMood m) => ytm.mood(m);
  Future<ClientAlbum> album(String browseId) => ytm.album(browseId);
  Future<ClientPlaylist> playlist(String browseId) => ytm.playlist(browseId);

  /// Every track of a YouTube Music playlist: the first page and then its
  /// continuation pages (YouTube Music sends ~100 rows a page), up to
  /// [maxTracks]. Rows repeated across pages are dropped (same video id).
  /// Stops early, keeping what it has, when [cancelled] says the page that
  /// asked has gone, or when a later page fails.
  Future<List<ClientTrack>> playlistAllTracks(
    String browseId, {
    int maxTracks = 1000,
    int maxPages = 12,
    bool Function()? cancelled,
  }) async {
    final first = await ytm.playlist(browseId);
    final seen = <String>{};
    final out = <ClientTrack>[];
    void add(Iterable<ClientTrack> tracks) {
      for (final t in tracks) {
        final key = t.ytVideoId ?? t.key;
        if (seen.add(key)) out.add(t);
      }
    }

    add(first.tracks);
    var token = first.continuation;
    var pages = 1;
    final tokens = <String>{};
    while (token != null &&
        token.isNotEmpty &&
        tokens.add(token) &&
        out.length < maxTracks &&
        pages < maxPages) {
      if (cancelled?.call() ?? false) break;
      final ClientPlaylist page;
      try {
        page = await ytm.playlistContinuation(token);
      } catch (_) {
        break;
      }
      pages++;
      final before = out.length;
      add(page.tracks);
      // A page that adds nothing new would loop forever on a bad token.
      if (out.length == before) break;
      token = page.continuation;
    }
    return out.length > maxTracks ? out.sublist(0, maxTracks) : out;
  }

  Future<ClientArtist> artist(String browseId) => ytm.artist(browseId);

  /// Radio seeded by [seed]; a Spotify-only seed is matched first.
  Future<List<ClientTrack>> radio(ClientTrack seed) async {
    final playable = await toPlayable(seed);
    if (playable == null) return const [];
    return ytm.radio(playable.ytVideoId!);
  }

  /// Ensures a track carries a YouTube videoId (matching Spotify tracks).
  Future<ClientTrack?> toPlayable(ClientTrack t) =>
      t.isPlayable ? Future.value(t) : matcher.match(t);

  // ---- Spotify library ----------------------------------------------------

  Future<List<ClientPlaylist>> spotifyPlaylists() async =>
      await spotifyAvailable ? spotify!.userPlaylists() : const [];

  Future<List<ClientTrack>> spotifyPlaylistTracks(String id) async =>
      await spotifyAvailable ? spotify!.playlistTracks(id) : const [];

  Future<List<ClientTrack>> spotifyLikedSongs() async =>
      await spotifyAvailable ? spotify!.likedSongs() : const [];

  static Future<T> _safe<T>(Future<T> Function() f, T fallback) async {
    try {
      return await f();
    } catch (_) {
      return fallback;
    }
  }
}
