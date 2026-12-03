// Plays Client (online) tracks through the app's own playback queue.
//
// An online track becomes a plain Song whose path is its stream URL, tagged
// with its YouTube id (OnlineStreamHook). Only the tapped track is resolved
// up front; the rest of the queue keeps a placeholder path and is resolved
// by the player right before it loads, so a long list costs one request,
// and URLs that expired while queued are fetched again. Rows without a
// YouTube id (Spotify playlists and liked songs, trending titles) are
// matched the same lazy way: one search when the row is about to play.

import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/library/presentation/providers/library/library_notifier.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/stars/data/star_models.dart';

import '../data/models/client_models.dart';
import '../data/radio_shaping.dart';
import '../mrtehran/mrt_providers.dart';
import '../data/title_cleaner.dart';
import '../providers/client_providers.dart';
import '../trending/trending_repository.dart';

enum ClientPlayResult {
  played,

  /// No YouTube match / no stream for the track.
  notPlayable,

  /// The device is offline.
  offline,

  /// A newer tap (another row, a radio, a station) started while this one
  /// was still resolving; this one was dropped so it cannot replace the
  /// newer queue when its slower network call finally returns.
  superseded,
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

/// The queued Song for a track without a YouTube id: a placeholder that the
/// player matches and resolves right before it loads (see
/// [ClientPlayback]'s refresher).
Song pendingMatchSongFor(ClientTrack track) {
  final song = Song()
    ..path = OnlineStreamHook.pendingMatchPath(track.key)
    ..title = track.title
    ..artist = track.artistLine.isEmpty ? null : track.artistLine
    ..album = track.album
    ..artPath = track.artworkUrl
    ..duration = track.duration?.inMilliseconds
    ..dateAdded = DateTime.now();
  OnlineStreamHook.markPendingMatch(song, track.key);
  _unmatchedTracks[song] = track;
  return song;
}

/// The Song the queue holds for a MrTehran track: its own audio URL.
Song directSongFor(ClientTrack track) {
  final song = Song()
    ..path = track.mrtAudioUrl!
    ..title = track.title
    ..artist = track.artistLine.isEmpty ? null : track.artistLine
    ..album = track.album
    ..artPath = track.artworkUrl
    ..duration = track.duration?.inMilliseconds
    ..dateAdded = DateTime.now();
  OnlineStreamHook.markDirect(song);
  return song;
}

/// Pending songs of the Iran parts of Client: MrTehran is tried before the
/// YouTube Music match.
final Expando<bool> _preferMrt = Expando<bool>('nova.preferMrt');

/// The Client track behind each still unmatched queued Song.
final Expando<ClientTrack> _unmatchedTracks = Expando<ClientTrack>(
  'nova.unmatchedTrack',
);

/// A trending row as shown and as searched: Telegram and YouTube titles
/// carry channel links, @handles, "Official Video" and remix credits, so
/// they go through the title cleaner first. A remix keeps "(Remix)" in its
/// title so the matcher only accepts a remix.
@immutable
class TrendingDisplay {
  const TrendingDisplay({
    required this.title,
    required this.artist,
    required this.isRemix,
    this.remixBy,
  });

  final String title;

  /// Primary and featured artists, comma-separated; empty when the source
  /// only named a channel or link.
  final String artist;
  final bool isRemix;
  final String? remixBy;

  /// The title the YouTube Music search is matched against.
  String get searchTitle => isRemix ? '$title (Remix)' : title;

  static final Map<String, TrendingDisplay> _cache = {};

  /// Cleans [item]'s title and artist (cached: rows rebuild often).
  factory TrendingDisplay.of(TrendingItem item) {
    final key = '${item.title}\u0000${item.artist}';
    final hit = _cache[key];
    if (hit != null) return hit;
    final c = cleanTitle(item.title, rawArtist: item.artist);
    final title = c.title.isEmpty ? item.title.trim() : c.title;
    final display = TrendingDisplay(
      title: title,
      artist: [...c.artists, ...c.featured].join(', '),
      isRemix: c.isRemix,
      remixBy: c.remixBy,
    );
    if (_cache.length > 600) _cache.clear();
    return _cache[key] = display;
  }
}

ClientTrack trackForTrending(TrendingItem item) {
  final d = TrendingDisplay.of(item);
  return unmatchedTrack(
    title: d.searchTitle,
    artist: d.artist.split(', ').first,
    artworkUrl: item.artwork,
  );
}

class ClientPlayback {
  ClientPlayback(this._ref) {
    OnlineStreamHook.refresher = _refresh;
  }

  final Ref _ref;

  /// Bumped by every user request that ends in a new queue. A request that
  /// finishes its network work after a newer one started is dropped
  /// (taps on two rows in a row, a radio still loading when a song is
  /// tapped).
  int _generation = 0;

  int _begin() => ++_generation;
  bool _stale(int generation) => generation != _generation;

  Future<bool> _refresh(Song song, {bool force = false}) async {
    final repo = _ref.read(streamRepositoryProvider);
    final quality = _ref.read(currentAudioQualityProvider);
    if (OnlineStreamHook.pendingMatchOf(song) != null) {
      final track = _unmatchedTracks[song];
      if (track == null) return false;
      if (_preferMrt[song] == true) {
        final direct = await matchOnMrtehran(track);
        if (direct != null) {
          OnlineStreamHook.markDirect(song);
          _unmatchedTracks[song] = null;
          song.path = direct.mrtAudioUrl!;
          return true;
        }
      }
      // Throws TrackNotPlayable when no convincing match exists.
      final (playable, stream) = await repo.resolveTrack(track, quality);
      OnlineStreamHook.mark(song, playable.ytVideoId!);
      _unmatchedTracks[song] = null;
      song.path = stream.url.toString();
      return true;
    }
    final id = OnlineStreamHook.videoIdOf(song);
    if (id == null) return true;
    final stream = await repo.resolve(id, quality, forceRefresh: force);
    song.path = stream.url.toString();
    return true;
  }

  /// Plays [entries] from [index]. Only the tapped entry is matched and
  /// resolved now. Online entries without a YouTube id elsewhere in the
  /// list are queued as placeholders and matched right before they play
  /// (one search each, and only for rows that actually play).
  ///
  /// With [preferMrtehran] (the Iran parts of Client) unmatched rows are
  /// looked up on MrTehran first and fall back to YouTube Music.
  Future<ClientPlayResult> play(
    List<ClientQueueEntry> entries,
    int index, {
    bool preferMrtehran = false,
  }) => _play(entries, index, _begin(), preferMrtehran: preferMrtehran);

  Future<ClientPlayResult> _play(
    List<ClientQueueEntry> entries,
    int index,
    int generation, {
    bool preferMrtehran = false,
  }) async {
    if (_stale(generation)) return ClientPlayResult.superseded;
    if (index < 0 || index >= entries.length) {
      return ClientPlayResult.notPlayable;
    }
    final tapped = entries[index];
    Song? first = tapped.local;
    if (first == null && tapped.track!.isDirect) {
      if (_ref.read(clientOfflineProvider)) return ClientPlayResult.offline;
      first = directSongFor(tapped.track!);
    }
    if (first == null && preferMrtehran && !tapped.track!.canPlayNow) {
      if (_ref.read(clientOfflineProvider)) return ClientPlayResult.offline;
      final direct = await matchOnMrtehran(tapped.track!);
      if (_stale(generation)) return ClientPlayResult.superseded;
      if (direct != null) first = directSongFor(direct);
    }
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
        if (_stale(generation)) return ClientPlayResult.superseded;
        debugPrint('client: cannot play ${tapped.track!.title}: $e');
        return ClientPlayResult.notPlayable;
      }
      if (_stale(generation)) return ClientPlayResult.superseded;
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
      } else if (e.track!.isDirect) {
        queue.add(directSongFor(e.track!));
      } else if (e.track!.isPlayable) {
        queue.add(onlineSongFor(e.track!));
      } else {
        final pending = pendingMatchSongFor(e.track!);
        if (preferMrtehran) _preferMrt[pending] = true;
        queue.add(pending);
      }
    }
    _ref
        .read(playbackProvider.notifier)
        .setPlaylist(queue, initialIndex: start);
    return ClientPlayResult.played;
  }

  Future<ClientPlayResult> playTracks(List<ClientTrack> tracks, int index) =>
      play([for (final t in tracks) ClientQueueEntry.online(t)], index);

  Future<ClientPlayResult> _playTracks(
    List<ClientTrack> tracks,
    int index,
    int generation,
  ) => _play(
    [for (final t in tracks) ClientQueueEntry.online(t)],
    index,
    generation,
  );

  /// [track] found on MrTehran (one search), or null when MrTehran is not
  /// set up, fails, or has no convincing match.
  Future<ClientTrack?> matchOnMrtehran(ClientTrack track) async {
    final repo = _ref.read(mrtRepositoryProvider);
    if (repo == null) return null;
    try {
      final q = [
        track.primaryArtist,
        track.title,
      ].where((s) => s.trim().isNotEmpty).join(' ');
      return pickMrtMatch(track, await mrtSongs(repo, q));
    } catch (e) {
      debugPrint('client: MrTehran lookup failed, using YouTube Music: $e');
      return null;
    }
  }

  /// Plays [tracks] in a random order (the Shuffle button of a playlist).
  Future<ClientPlayResult> shuffleTracks(
    List<ClientTrack> tracks, {
    Random? random,
  }) {
    if (tracks.isEmpty) return Future.value(ClientPlayResult.notPlayable);
    final shuffled = List<ClientTrack>.of(tracks)..shuffle(random);
    return playTracks(shuffled, 0);
  }

  /// Starts a YouTube Music radio seeded by [seed] (matched first when it
  /// has no YouTube id). The seed itself leads the queue.
  Future<ClientPlayResult> startRadio(ClientTrack seed) =>
      _startRadio(seed, _begin());

  Future<ClientPlayResult> _startRadio(ClientTrack seed, int generation) async {
    if (_ref.read(clientOfflineProvider)) return ClientPlayResult.offline;
    List<ClientTrack> radio;
    try {
      radio = await _ref.read(catalogRepositoryProvider).radio(seed);
    } catch (e) {
      debugPrint('client: radio for ${seed.title} failed: $e');
      radio = const [];
    }
    if (_stale(generation)) return ClientPlayResult.superseded;
    if (radio.isEmpty) return ClientPlayResult.notPlayable;
    // The radio's first entry is the seed's own match when the seed had no
    // YouTube id; otherwise the seed leads. Then one copy of each song, at
    // most four per artist, never the same artist back to back.
    final head = seed.isPlayable ? seed : radio.first;
    final rest = radio.where((t) => t.ytVideoId != head.ytVideoId).toList();
    return _playTracks(shapeRadioQueue(head, rest), 0, generation);
  }

  /// A mood station: the YouTube Music songs for [query], then a radio
  /// from the first of them. When the radio is unavailable the search
  /// results themselves are the queue.
  Future<ClientPlayResult> startMoodStation(String query) async {
    final generation = _begin();
    if (_ref.read(clientOfflineProvider)) return ClientPlayResult.offline;
    // Persian moods: MrTehran first, YouTube Music when it cannot answer.
    final mrt = _ref.read(mrtRepositoryProvider);
    if (mrt != null && isIranQuery(query)) {
      try {
        final found = await mrtSongs(mrt, query);
        if (_stale(generation)) return ClientPlayResult.superseded;
        if (found.isNotEmpty) return await _playTracks(found, 0, generation);
      } catch (e) {
        debugPrint('client: MrTehran station "$query" failed: $e');
      }
    }
    List<ClientTrack> songs;
    try {
      songs = await _ref.read(catalogRepositoryProvider).ytm.searchSongs(query);
    } catch (e) {
      debugPrint('client: mood station "$query" failed: $e');
      return ClientPlayResult.notPlayable;
    }
    if (_stale(generation)) return ClientPlayResult.superseded;
    songs = songs.where((t) => t.isPlayable).toList();
    if (songs.isEmpty) return ClientPlayResult.notPlayable;
    final radio = await _startRadio(songs.first, generation);
    if (radio != ClientPlayResult.notPlayable) return radio;
    return _playTracks(songs, 0, generation);
  }

  /// Plays a Top-of-the-week list: `lc:` entries the user has on this phone
  /// play the local file, the rest stream.
  Future<ClientPlayResult> playTopWeek(
    List<TopWeekItem> items,
    int index,
  ) async {
    final generation = _begin();
    Map<String, String>? localIndex;
    try {
      localIndex = await _ref.read(localStarIndexProvider.future);
    } catch (_) {
      localIndex = null;
    }
    final songs = _ref.read(libraryProvider).songs;
    return _play(
      [
        for (final i in items)
          if (_lookupLocal(localIndex, songs, i.trackId) case final Song local)
            ClientQueueEntry.local(local)
          else
            ClientQueueEntry.online(trackForTopWeek(i)),
      ],
      index,
      generation,
    );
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
