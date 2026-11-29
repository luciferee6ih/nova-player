// Plays Client (online) tracks through the app's own playback queue.
//
// An online track becomes a plain Song whose path is its stream URL, tagged
// with its YouTube id (OnlineStreamHook). Only the tapped track is resolved
// up front; the rest of the queue keeps a placeholder path and is resolved
// by the player right before it loads, so a long list costs one request,
// and URLs that expired while queued are fetched again.

import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/library/presentation/providers/library/library_notifier.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/stars/data/star_models.dart';

import '../data/models/client_models.dart';
import '../providers/client_providers.dart';
import '../trending/trending_repository.dart';

enum ClientPlayResult {
  played,

  /// No YouTube match / no stream for the track.
  notPlayable,

  /// The device is offline.
  offline,
}

/// What the Client screen can put in the queue: an online track, or a song
/// from the user's own library (a local `lc:` Top-of-the-week entry).
@immutable
class ClientQueueEntry {
  const ClientQueueEntry.online(ClientTrack this.track) : local = null;
  const ClientQueueEntry.local(Song this.local) : track = null;

  final ClientTrack? track;
  final Song? local;
}

/// Builds the Song the queue holds for [track] (which must have a video id).
Song onlineSongFor(ClientTrack track, {String? streamUrl}) {
  final id = track.ytVideoId!;
  final song = Song()
    ..path = streamUrl ?? OnlineStreamHook.pendingPath(id)
    ..title = track.title
    ..artist = track.artistLine.isEmpty ? null : track.artistLine
    ..album = track.album
    ..artPath = track.artworkUrl
    ..duration = track.duration?.inMilliseconds
    ..dateAdded = DateTime.now();
  OnlineStreamHook.mark(song, id);
  return song;
}

/// A Client track for a title/artist pair (trending, Top-of-the-week rows
/// without a YouTube id): Spotify-shaped, so the matcher finds its stream.
ClientTrack unmatchedTrack({
  required String title,
  required String artist,
  String? artworkUrl,
}) => ClientTrack(
  title: title,
  artists: artist.isEmpty ? const [] : [ClientArtistRef(artist)],
  artworkUrl: artworkUrl,
  source: ClientSource.spotify,
);

ClientTrack trackForTopWeek(TopWeekItem item) {
  final id = item.trackId;
  if (id.startsWith('yt:') && id.length > 3) {
    return ClientTrack(
      title: item.title,
      artists: item.artist.isEmpty ? const [] : [ClientArtistRef(item.artist)],
      artworkUrl: item.artwork,
      ytVideoId: id.substring(3),
      source: ClientSource.ytm,
    );
  }
  return unmatchedTrack(
    title: item.title,
    artist: item.artist,
    artworkUrl: item.artwork,
  );
}

ClientTrack trackForTrending(TrendingItem item) => unmatchedTrack(
  title: item.title,
  artist: item.artist,
  artworkUrl: item.artwork,
);

class ClientPlayback {
  ClientPlayback(this._ref) {
    OnlineStreamHook.refresher = _refresh;
  }

  final Ref _ref;

  Future<bool> _refresh(Song song, {bool force = false}) async {
    final id = OnlineStreamHook.videoIdOf(song);
    if (id == null) return true;
    final repo = _ref.read(streamRepositoryProvider);
    final quality = _ref.read(currentAudioQualityProvider);
    final stream = await repo.resolve(id, quality, forceRefresh: force);
    song.path = stream.url.toString();
    return true;
  }

  /// Plays [entries] from [index]. Only the tapped entry is matched and
  /// resolved now; online entries without a YouTube id elsewhere in the
  /// list are left out (matching every row would cost a search each).
  Future<ClientPlayResult> play(
    List<ClientQueueEntry> entries,
    int index,
  ) async {
    if (index < 0 || index >= entries.length) {
      return ClientPlayResult.notPlayable;
    }
    final tapped = entries[index];
    Song? first = tapped.local;
    if (first == null) {
      if (_ref.read(clientOfflineProvider)) return ClientPlayResult.offline;
      try {
        final (playable, stream) = await _ref
            .read(streamRepositoryProvider)
            .resolveTrack(
              tapped.track!,
              _ref.read(currentAudioQualityProvider),
            );
        first = onlineSongFor(playable, streamUrl: stream.url.toString());
      } catch (e) {
        debugPrint('client: cannot play ${tapped.track!.title}: $e');
        return ClientPlayResult.notPlayable;
      }
    }

    final queue = <Song>[];
    var start = 0;
    for (var i = 0; i < entries.length; i++) {
      if (i == index) {
        start = queue.length;
        queue.add(first);
        continue;
      }
      final e = entries[i];
      if (e.local != null) {
        queue.add(e.local!);
      } else if (e.track!.isPlayable) {
        queue.add(onlineSongFor(e.track!));
      }
    }
    _ref
        .read(playbackProvider.notifier)
        .setPlaylist(queue, initialIndex: start);
    return ClientPlayResult.played;
  }

  Future<ClientPlayResult> playTracks(List<ClientTrack> tracks, int index) =>
      play([for (final t in tracks) ClientQueueEntry.online(t)], index);

  /// Plays a Top-of-the-week list: `lc:` entries the user has on this phone
  /// play the local file, the rest stream.
  Future<ClientPlayResult> playTopWeek(
    List<TopWeekItem> items,
    int index,
  ) async {
    Map<String, String>? localIndex;
    try {
      localIndex = await _ref.read(localStarIndexProvider.future);
    } catch (_) {
      localIndex = null;
    }
    final songs = _ref.read(libraryProvider).songs;
    return play([
      for (final i in items)
        if (_lookupLocal(localIndex, songs, i.trackId) case final Song local)
          ClientQueueEntry.local(local)
        else
          ClientQueueEntry.online(trackForTopWeek(i)),
    ], index);
  }
}

final clientPlaybackProvider = Provider<ClientPlayback>(ClientPlayback.new);

// ---- Local songs behind `lc:` ids -----------------------------------------

typedef _SongKey = ({String title, String? artist, String path});

Map<String, String> _buildLocalIndex(List<_SongKey> keys) => {
  for (final k in keys) localTrackId(title: k.title, artist: k.artist): k.path,
};

/// `lc:<hash>` -> library path, for every song in the library. Hashing a
/// big library takes a while, so it runs on a background isolate.
final localStarIndexProvider = FutureProvider<Map<String, String>>((ref) async {
  final songs = ref.watch(libraryProvider.select((s) => s.songs));
  if (songs.isEmpty) return const {};
  final keys = [
    for (final s in songs) (title: s.title, artist: s.artist, path: s.path),
  ];
  if (keys.length < 200) return _buildLocalIndex(keys);
  return Isolate.run(() => _buildLocalIndex(keys));
});

/// The library song a Top-of-the-week `lc:` id stands for, if present.
Song? localSongForStarId(Ref ref, String trackId) => _lookupLocal(
  ref.read(localStarIndexProvider).value,
  ref.read(libraryProvider).songs,
  trackId,
);

Song? _lookupLocal(Map<String, String>? index, List<Song> songs, String id) {
  final path = index?[id];
  if (path == null) return null;
  for (final s in songs) {
    if (s.path == path) return s;
  }
  return null;
}

/// Same as [localSongForStarId] for widgets.
Song? localSongForStarIdW(WidgetRef ref, String trackId) => _lookupLocal(
  ref.read(localStarIndexProvider).value,
  ref.read(libraryProvider).songs,
  trackId,
);
