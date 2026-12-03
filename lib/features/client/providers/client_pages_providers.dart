// Data of the Client pages behind the second bar: Spotify playlists, the
// tracks of an opened playlist, YouTube Music mood pages, the radio seed
// search and the songs starred on this phone. All reuse the existing
// repositories (catalog_repository.dart); nothing here talks HTTP itself.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/library/presentation/providers/library/paged_songs_notifier.dart';

import '../data/models/client_models.dart';
import '../mrtehran/mrt_providers.dart';
import '../mrtehran/mrt_repository.dart';
import '../sources/spotify_client.dart';
import 'client_providers.dart';
import 'spotify_connect_providers.dart';

/// The signed-in Spotify user's playlists (owned and followed); empty when
/// signed out.
final spotifyPlaylistsProvider = FutureProvider<List<ClientPlaylist>>((ref) {
  if (!ref.watch(spotifyConnectProvider.select((s) => s.connected))) {
    return const [];
  }
  return ref.watch(catalogRepositoryProvider).spotifyPlaylists();
}, retry: (count, error) => null);

/// Spotify refused a playlist's items: since February 2026 it only returns
/// them for playlists the user owns or collaborates on.
class ClientPlaylistRestricted implements Exception {
  const ClientPlaylistRestricted();
  @override
  String toString() => 'ClientPlaylistRestricted';
}

/// Which playlist to load: its source and its Spotify id / YouTube Music
/// browse id.
typedef ClientPlaylistKey = ({ClientSource source, String id});

/// The key of [playlist], or null when it has no id to load it by.
ClientPlaylistKey? clientPlaylistKeyOf(ClientPlaylist playlist) {
  final mrt = playlist.mrtId;
  if (mrt != null && mrt.length > 3) {
    return (source: ClientSource.mrtehran, id: mrt);
  }
  final sp = playlist.spotifyPlaylistId;
  if (sp != null && sp.isNotEmpty) {
    return (source: ClientSource.spotify, id: sp);
  }
  final yt = playlist.ytBrowseId;
  if (yt != null && yt.isNotEmpty) return (source: ClientSource.ytm, id: yt);
  return null;
}

/// The tracks of one playlist. Spotify rows have no YouTube id; they are
/// matched when they play (client_playback.dart).
final clientPlaylistTracksProvider = FutureProvider.autoDispose
    .family<List<ClientTrack>, ClientPlaylistKey>((ref, key) async {
      if (ref.watch(clientOfflineProvider)) {
        throw const ClientOfflineException();
      }
      if (key.source == ClientSource.mrtehran) {
        final mrt = ref.watch(mrtRepositoryProvider);
        if (mrt == null) throw const MrtException(MrtFailure.notConfigured);
        return loadMrtList(mrt, key.id);
      }
      final repo = ref.watch(catalogRepositoryProvider);
      if (key.source == ClientSource.spotify) {
        try {
          return await repo.spotifyPlaylistTracks(key.id);
        } on SpotifyApiException catch (e) {
          if (e.statusCode == 403 || e.statusCode == 404) {
            throw const ClientPlaylistRestricted();
          }
          rethrow;
        }
      }
      // An album opened as a playlist (MPREb_… browse id).
      if (key.id.startsWith('MPRE')) {
        final album = await repo.album(key.id);
        return album.tracks;
      }
      // Every page, not only the first ~100 rows; fetching stops when the
      // page is closed (the provider is disposed).
      var disposed = false;
      ref.onDispose(() => disposed = true);
      return repo.playlistAllTracks(key.id, cancelled: () => disposed);
    }, retry: (count, error) => null);

/// A YouTube Music artist page (top songs, albums, singles, similar
/// artists) by its browse id.
final clientArtistProvider = FutureProvider.autoDispose
    .family<ClientArtist, String>((ref, browseId) async {
      if (ref.watch(clientOfflineProvider)) {
        throw const ClientOfflineException();
      }
      return ref.watch(catalogRepositoryProvider).artist(browseId);
    }, retry: (count, error) => null);

/// The shelves (mostly playlists) of a YouTube Music mood / genre page.
final clientMoodSectionsProvider = FutureProvider.autoDispose
    .family<List<ClientSection>, ClientMood>((ref, mood) {
      if (ref.watch(clientOfflineProvider)) {
        throw const ClientOfflineException();
      }
      return ref.watch(catalogRepositoryProvider).mood(mood);
    }, retry: (count, error) => null);

class RadioSeedQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
}

/// What the user typed into the Radio page's seed search.
final radioSeedQueryProvider = NotifierProvider<RadioSeedQueryNotifier, String>(
  RadioSeedQueryNotifier.new,
);

/// YouTube Music songs for the radio seed search (debounced like Search).
final radioSeedResultsProvider = FutureProvider.autoDispose<List<ClientTrack>>((
  ref,
) async {
  final query = ref.watch(radioSeedQueryProvider).trim();
  if (query.isEmpty) return const [];
  if (ref.watch(clientOfflineProvider)) throw const ClientOfflineException();
  final repo = ref.watch(catalogRepositoryProvider);
  final delay = ref.read(searchDebounceProvider);
  if (delay > Duration.zero) {
    var cancelled = false;
    ref.onDispose(() => cancelled = true);
    await Future<void>.delayed(delay);
    if (cancelled) return const [];
  }
  final songs = await repo.ytm.searchSongs(query);
  return songs.where((t) => t.isPlayable).toList();
}, retry: (count, error) => null);

/// Songs starred (favorited) in the offline library: the first page of the
/// Favorites list, for the Client Library page.
final clientLocalStarredProvider = Provider.autoDispose<AsyncValue<List<Song>>>(
  (ref) => ref.watch(favoritesProvider),
);

/// An album shown on the playlist page (Play all / Shuffle): by the
/// playlist that backs it when known, else by its album id. Null when it
/// has neither.
ClientPlaylist? clientPlaylistForAlbum(ClientAlbum album) {
  final pl = album.ytPlaylistId;
  final id = pl != null && pl.isNotEmpty
      ? 'VL$pl'
      : (album.ytBrowseId?.isNotEmpty ?? false)
      ? album.ytBrowseId
      : null;
  if (id == null) return null;
  return ClientPlaylist(
    title: album.title,
    subtitle: [
      album.artistLine,
      ?album.year,
    ].where((x) => x.isNotEmpty).join(' · '),
    artworkUrl: album.artworkUrl,
    ytBrowseId: id,
    source: ClientSource.ytm,
  );
}

/// YouTube Music's Explore shelves (new albums, charts, videos…).
final clientExploreProvider = FutureProvider<List<ClientSection>>((ref) {
  if (ref.watch(clientOfflineProvider)) throw const ClientOfflineException();
  return ref.watch(catalogRepositoryProvider).explore();
}, retry: (count, error) => null);
