// MrTehran catalogue as the NOVA Worker serves it (/v1/mrt/*): camelCase,
// absolute https media URLs on the MrTehran CDN. Pure Dart.

import '../data/models/client_models.dart';

String? _s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
int _n(Object? v) => v is num && v.isFinite && v > 0 ? v.toInt() : 0;
String? _https(Object? v) {
  final s = _s(v);
  if (s == null) return null;
  final u = Uri.tryParse(s);
  return u != null && u.scheme == 'https' && u.host.endsWith('cdnmrtehran.ir')
      ? s
      : null;
}

List<T> _list<T>(Object? raw, T? Function(Object?) f) => [
  if (raw is List)
    for (final x in raw)
      if (f(x) case final T v) v,
];

class MrtTrack {
  const MrtTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.audio,
    this.albumId,
    this.albumTitle,
    this.artwork,
    this.thumbnail,
    this.duration = Duration.zero,
    this.plays = 0,
    this.likes = 0,
    this.releaseDate,
  });

  final String id;
  final String title;
  final String artist;
  final String audio;
  final String? albumId;
  final String? albumTitle;
  final String? artwork;
  final String? thumbnail;
  final Duration duration;
  final int plays;
  final int likes;
  final String? releaseDate;

  static MrtTrack? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['id']);
    final audio = _https(raw['audio']);
    if (id == null || audio == null) return null;
    return MrtTrack(
      id: id,
      title: _s(raw['title']) ?? '',
      artist: _s(raw['artist']) ?? '',
      audio: audio,
      albumId: _s(raw['albumId']),
      albumTitle: _s(raw['albumTitle']),
      artwork: _https(raw['artwork']),
      thumbnail: _https(raw['thumbnail']),
      duration: Duration(seconds: _n(raw['duration'])),
      plays: _n(raw['plays']),
      likes: _n(raw['likes']),
      releaseDate: _s(raw['releaseDate']),
    );
  }

  /// The Client track the player queues: plays [audio] directly.
  ClientTrack toClientTrack() => ClientTrack(
    title: title,
    artists: [
      for (final a in artist.split(RegExp(r'\s*(?:&|,| feat\.? | ft\.? )\s*')))
        if (a.trim().isNotEmpty) ClientArtistRef(a.trim()),
    ],
    album: albumTitle,
    albumId: albumId,
    duration: duration == Duration.zero ? null : duration,
    artworkUrl: artwork ?? thumbnail,
    mrtTrackId: id,
    mrtAudioUrl: audio,
    source: ClientSource.mrtehran,
  );
}

class MrtPlaylist {
  const MrtPlaylist({
    required this.id,
    required this.name,
    this.thumbnail,
    this.followers = 0,
  });
  final String id;
  final String name;
  final String? thumbnail;
  final int followers;

  static MrtPlaylist? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['id']);
    if (id == null) return null;
    return MrtPlaylist(
      id: id,
      name: _s(raw['name']) ?? '',
      thumbnail: _https(raw['thumbnail']),
      followers: _n(raw['followers']),
    );
  }

  ClientPlaylist toClientPlaylist() => ClientPlaylist(
    title: name,
    artworkUrl: thumbnail,
    mrtId: 'pl:$id',
    source: ClientSource.mrtehran,
  );
}

class MrtArtist {
  const MrtArtist({
    required this.id,
    required this.name,
    this.wallpaper,
    this.followers = 0,
    this.totalPlays = 0,
  });
  final String id;
  final String name;
  final String? wallpaper;
  final int followers;
  final int totalPlays;

  static MrtArtist? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['id']);
    if (id == null) return null;
    return MrtArtist(
      id: id,
      name: _s(raw['name']) ?? '',
      wallpaper: _https(raw['wallpaper']),
      followers: _n(raw['followers']),
      totalPlays: _n(raw['totalPlays']),
    );
  }
}

class MrtAlbum {
  const MrtAlbum({
    required this.id,
    required this.title,
    required this.artist,
    this.artwork,
    this.tracksCount = 0,
  });
  final String id;
  final String title;
  final String artist;
  final String? artwork;
  final int tracksCount;

  static MrtAlbum? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['id']);
    if (id == null) return null;
    return MrtAlbum(
      id: id,
      title: _s(raw['title']) ?? '',
      artist: _s(raw['artist']) ?? '',
      artwork: _https(raw['artwork']),
      tracksCount: _n(raw['tracksCount']),
    );
  }

  ClientPlaylist toClientPlaylist() => ClientPlaylist(
    title: title,
    owner: artist,
    artworkUrl: artwork,
    trackCount: tracksCount == 0 ? null : tracksCount,
    mrtId: 'al:$id',
    source: ClientSource.mrtehran,
  );
}

enum MrtShelfKind { tracks, playlists }

class MrtShelf {
  const MrtShelf({
    required this.id,
    required this.kind,
    this.tracks = const [],
    this.playlists = const [],
  });
  final String id;
  final MrtShelfKind kind;
  final List<MrtTrack> tracks;
  final List<MrtPlaylist> playlists;

  static MrtShelf? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['id']);
    if (id == null) return null;
    if (raw['kind'] == 'playlists') {
      final p = _list(raw['playlists'], MrtPlaylist.tryParse);
      return p.isEmpty
          ? null
          : MrtShelf(id: id, kind: MrtShelfKind.playlists, playlists: p);
    }
    final t = _list(raw['tracks'], MrtTrack.tryParse);
    return t.isEmpty
        ? null
        : MrtShelf(id: id, kind: MrtShelfKind.tracks, tracks: t);
  }
}

class MrtHome {
  const MrtHome(this.shelves);
  final List<MrtShelf> shelves;
  static MrtHome parse(Object? raw) =>
      MrtHome(raw is Map ? _list(raw['shelves'], MrtShelf.tryParse) : const []);
}

class MrtSearchResults {
  const MrtSearchResults({
    this.tracks = const [],
    this.artists = const [],
    this.albums = const [],
    this.playlists = const [],
  });
  final List<MrtTrack> tracks;
  final List<MrtArtist> artists;
  final List<MrtAlbum> albums;
  final List<MrtPlaylist> playlists;
  bool get isEmpty =>
      tracks.isEmpty && artists.isEmpty && albums.isEmpty && playlists.isEmpty;

  static MrtSearchResults parse(Object? raw) => raw is! Map
      ? const MrtSearchResults()
      : MrtSearchResults(
          tracks: _list(raw['tracks'], MrtTrack.tryParse),
          artists: _list(raw['artists'], MrtArtist.tryParse),
          albums: _list(raw['albums'], MrtAlbum.tryParse),
          playlists: _list(raw['playlists'], MrtPlaylist.tryParse),
        );
}

class MrtArtistPage {
  const MrtArtistPage({
    required this.artist,
    this.topSongs = const [],
    this.singles = const [],
    this.albums = const [],
    this.playlists = const [],
    this.similar = const [],
  });
  final MrtArtist artist;
  final List<MrtTrack> topSongs;
  final List<MrtTrack> singles;
  final List<MrtAlbum> albums;
  final List<MrtPlaylist> playlists;
  final List<MrtArtist> similar;

  static MrtArtistPage? tryParse(Object? raw, String id) {
    if (raw is! Map) return null;
    return MrtArtistPage(
      artist:
          MrtArtist.tryParse(raw['artist']) ?? MrtArtist(id: id, name: ''),
      topSongs: _list(raw['topSongs'], MrtTrack.tryParse),
      singles: _list(raw['singles'], MrtTrack.tryParse),
      albums: _list(raw['albums'], MrtAlbum.tryParse),
      playlists: _list(raw['playlists'], MrtPlaylist.tryParse),
      similar: _list(raw['similarArtists'], MrtArtist.tryParse),
    );
  }
}

/// One page of a paged track list (album, playlist, artist latest/top).
class MrtTrackPage {
  const MrtTrackPage({required this.tracks, required this.end, this.page = 1});
  final List<MrtTrack> tracks;
  final bool end;
  final int page;
  static MrtTrackPage parse(Object? raw) => raw is! Map
      ? const MrtTrackPage(tracks: [], end: true)
      : MrtTrackPage(
          tracks: _list(raw['tracks'], MrtTrack.tryParse),
          end: raw['end'] != false,
          page: _n(raw['page']) == 0 ? 1 : _n(raw['page']),
        );
}
