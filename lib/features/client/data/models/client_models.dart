// NOVA Player online "Client" engine: data models.
//
// Plain immutable value types shared by the YouTube Music and Spotify
// sources. They carry only what the catalogue gives us; nothing here talks
// to the network. All types are sendable across isolates (no closures, no
// handles), which the merge/dedupe step relies on.

/// Where a track (or other item) came from.
enum ClientSource {
  /// YouTube Music only (playable directly by its videoId).
  ytm,

  /// Spotify only (metadata; needs a YouTube match before it can play).
  spotify,

  /// Spotify metadata matched to a YouTube Music stream.
  hybrid,

  /// MrTehran catalogue: plays its own audio URL directly.
  mrtehran,
}

/// Which catalogue(s) the online screens should show.
enum SourceFilter {
  all,
  youtube,
  spotify;

  bool allows(ClientSource source) => switch (this) {
    SourceFilter.all => true,
    _ when source == ClientSource.mrtehran => this == SourceFilter.all,
    SourceFilter.youtube =>
      source == ClientSource.ytm || source == ClientSource.hybrid,
    SourceFilter.spotify =>
      source == ClientSource.spotify || source == ClientSource.hybrid,
  };
}

/// Requested audio quality. Mapped to an audio-only stream bitrate by the
/// stream resolver.
enum AudioQuality {
  /// Lowest bitrate audio-only stream (data saver).
  low,

  /// Closest to ~128 kbps.
  medium,

  /// Highest bitrate audio-only stream.
  high;

  /// Target bitrate in bits per second; `null` means "highest available".
  int? get targetBitsPerSecond => switch (this) {
    AudioQuality.low => 0,
    AudioQuality.medium => 128000,
    AudioQuality.high => null,
  };
}

/// Network type as far as quality selection is concerned.
enum NetworkKind { wifi, mobile, none }

/// Audio quality per network kind (e.g. high on Wi-Fi, medium on mobile).
class AudioQualityPrefs {
  const AudioQualityPrefs({
    this.wifi = AudioQuality.high,
    this.mobile = AudioQuality.medium,
  });

  final AudioQuality wifi;
  final AudioQuality mobile;

  AudioQuality forNetwork(NetworkKind kind) => switch (kind) {
    NetworkKind.wifi => wifi,
    NetworkKind.mobile => mobile,
    // Offline: whatever we pick will not be fetched; keep the cheap one.
    NetworkKind.none => AudioQuality.low,
  };

  AudioQualityPrefs copyWith({AudioQuality? wifi, AudioQuality? mobile}) =>
      AudioQualityPrefs(wifi: wifi ?? this.wifi, mobile: mobile ?? this.mobile);

  @override
  bool operator ==(Object other) =>
      other is AudioQualityPrefs &&
      other.wifi == wifi &&
      other.mobile == mobile;

  @override
  int get hashCode => Object.hash(wifi, mobile);
}

/// A reference to an artist as credited on a track/album row.
class ClientArtistRef {
  const ClientArtistRef(this.name, {this.ytBrowseId, this.spotifyId});

  final String name;
  final String? ytBrowseId;
  final String? spotifyId;

  @override
  bool operator ==(Object other) =>
      other is ClientArtistRef &&
      other.name == name &&
      other.ytBrowseId == ytBrowseId &&
      other.spotifyId == spotifyId;

  @override
  int get hashCode => Object.hash(name, ytBrowseId, spotifyId);

  @override
  String toString() => name;
}

/// Any item that can sit in a [ClientSection] shelf.
sealed class ClientItem {
  const ClientItem();
  String get title;
  String? get artworkUrl;
}

class ClientTrack extends ClientItem {
  const ClientTrack({
    required this.title,
    this.artists = const [],
    this.album,
    this.albumId,
    this.duration,
    this.artworkUrl,
    this.ytVideoId,
    this.spotifyTrackId,
    this.isrc,
    this.isExplicit = false,
    this.isVideo = false,
    this.mrtTrackId,
    this.mrtAudioUrl,
    required this.source,
  });

  @override
  final String title;
  final List<ClientArtistRef> artists;
  final String? album;

  /// YouTube browse id (MPRE…) or Spotify album id, depending on [source].
  final String? albumId;
  final Duration? duration;
  @override
  final String? artworkUrl;
  final String? ytVideoId;
  final String? spotifyTrackId;
  final String? isrc;
  final bool isExplicit;

  /// A music-video upload rather than a catalogue (ATV) track.
  final bool isVideo;

  /// MrTehran track id and its https audio URL on the MrTehran CDN.
  final String? mrtTrackId;
  final String? mrtAudioUrl;
  final ClientSource source;

  /// Plays straight from [mrtAudioUrl] (no YouTube resolve or match).
  bool get isDirect => mrtAudioUrl != null && mrtAudioUrl!.isNotEmpty;

  /// Can be queued right away: a YouTube id or a direct MrTehran URL.
  bool get canPlayNow => isPlayable || isDirect;

  String get artistLine => artists.map((a) => a.name).join(', ');
  String get primaryArtist => artists.isEmpty ? '' : artists.first.name;

  /// Can be handed to the stream resolver right away.
  bool get isPlayable => ytVideoId != null && ytVideoId!.isNotEmpty;

  /// Stable identity used by lists and caches.
  String get key => mrtTrackId != null
      ? 'mrt:$mrtTrackId'
      : ytVideoId != null
      ? 'yt:$ytVideoId'
      : spotifyTrackId != null
      ? 'sp:$spotifyTrackId'
      : 't:${title.toLowerCase()}|${primaryArtist.toLowerCase()}';

  ClientTrack copyWith({
    String? title,
    List<ClientArtistRef>? artists,
    String? album,
    String? albumId,
    Duration? duration,
    String? artworkUrl,
    String? ytVideoId,
    String? spotifyTrackId,
    String? isrc,
    bool? isExplicit,
    bool? isVideo,
    String? mrtTrackId,
    String? mrtAudioUrl,
    ClientSource? source,
  }) => ClientTrack(
    title: title ?? this.title,
    artists: artists ?? this.artists,
    album: album ?? this.album,
    albumId: albumId ?? this.albumId,
    duration: duration ?? this.duration,
    artworkUrl: artworkUrl ?? this.artworkUrl,
    ytVideoId: ytVideoId ?? this.ytVideoId,
    spotifyTrackId: spotifyTrackId ?? this.spotifyTrackId,
    isrc: isrc ?? this.isrc,
    isExplicit: isExplicit ?? this.isExplicit,
    isVideo: isVideo ?? this.isVideo,
    mrtTrackId: mrtTrackId ?? this.mrtTrackId,
    mrtAudioUrl: mrtAudioUrl ?? this.mrtAudioUrl,
    source: source ?? this.source,
  );

  @override
  bool operator ==(Object other) =>
      other is ClientTrack &&
      other.title == title &&
      _listEq(other.artists, artists) &&
      other.album == album &&
      other.albumId == albumId &&
      other.duration == duration &&
      other.artworkUrl == artworkUrl &&
      other.ytVideoId == ytVideoId &&
      other.spotifyTrackId == spotifyTrackId &&
      other.isrc == isrc &&
      other.isExplicit == isExplicit &&
      other.isVideo == isVideo &&
      other.mrtTrackId == mrtTrackId &&
      other.mrtAudioUrl == mrtAudioUrl &&
      other.source == source;

  @override
  int get hashCode => Object.hash(
    title,
    Object.hashAll(artists),
    album,
    duration,
    ytVideoId,
    spotifyTrackId,
    isrc,
    source,
  );

  @override
  String toString() =>
      'ClientTrack($title — $artistLine, ${duration?.inSeconds}s, '
      'yt=$ytVideoId sp=$spotifyTrackId isrc=$isrc ${source.name})';
}

class ClientAlbum extends ClientItem {
  const ClientAlbum({
    required this.title,
    this.artists = const [],
    this.year,
    this.artworkUrl,
    this.ytBrowseId,
    this.ytPlaylistId,
    this.spotifyAlbumId,
    this.tracks = const [],
    this.subtitle,
    required this.source,
  });

  @override
  final String title;
  final List<ClientArtistRef> artists;
  final String? year;
  @override
  final String? artworkUrl;

  /// MPREb_… browse id.
  final String? ytBrowseId;

  /// OLAK5uy_… playlist that backs the album (from the play button).
  final String? ytPlaylistId;
  final String? spotifyAlbumId;
  final List<ClientTrack> tracks;
  final String? subtitle;
  final ClientSource source;

  String get artistLine => artists.map((a) => a.name).join(', ');

  @override
  String toString() =>
      'ClientAlbum($title — $artistLine, ${tracks.length} tracks)';
}

class ClientArtist extends ClientItem {
  const ClientArtist({
    required this.name,
    this.artworkUrl,
    this.ytBrowseId,
    this.spotifyArtistId,
    this.subtitle,
    this.topTracks = const [],
    this.sections = const [],
    this.radioPlaylistId,
    this.shufflePlaylistId,
    required this.source,
  });

  final String name;
  @override
  String get title => name;
  @override
  final String? artworkUrl;
  final String? ytBrowseId;
  final String? spotifyArtistId;
  final String? subtitle;
  final List<ClientTrack> topTracks;
  final List<ClientSection> sections;
  final String? radioPlaylistId;
  final String? shufflePlaylistId;
  final ClientSource source;

  @override
  String toString() => 'ClientArtist($name, ${topTracks.length} top tracks)';
}

class ClientPlaylist extends ClientItem {
  const ClientPlaylist({
    required this.title,
    this.subtitle,
    this.owner,
    this.artworkUrl,
    this.ytBrowseId,
    this.spotifyPlaylistId,
    this.trackCount,
    this.tracks = const [],
    this.continuation,
    this.mrtId,
    required this.source,
  });

  @override
  final String title;
  final String? subtitle;
  final String? owner;
  @override
  final String? artworkUrl;

  /// VL… / PL… / RD… browse id.
  final String? ytBrowseId;
  final String? spotifyPlaylistId;
  final int? trackCount;
  final List<ClientTrack> tracks;

  /// Continuation token for the next page of tracks, if any.
  final String? continuation;

  /// MrTehran list: `pl:<playlistId>` or `al:<albumId>`.
  final String? mrtId;
  final ClientSource source;

  @override
  String toString() =>
      'ClientPlaylist($title, ${tracks.length}/${trackCount ?? '?'} tracks)';
}

/// A mood/genre tile from YouTube Music's "Moods & genres" page.
class ClientMood extends ClientItem {
  const ClientMood({
    required this.title,
    required this.browseId,
    this.params,
    this.colorArgb,
    this.group,
  });

  @override
  final String title;
  final String browseId;
  final String? params;

  /// Left stripe colour as 0xAARRGGBB, when the page gives one.
  final int? colorArgb;

  /// Section the tile was listed under ("Moods & moments", "Genres").
  final String? group;

  @override
  String? get artworkUrl => null;

  @override
  bool operator ==(Object other) =>
      other is ClientMood &&
      other.browseId == browseId &&
      other.params == params;

  @override
  int get hashCode => Object.hash(browseId, params);

  @override
  String toString() => 'ClientMood($title)';
}

/// A titled shelf (home feed row, artist carousel, search group…).
class ClientSection {
  const ClientSection({
    required this.title,
    this.subtitle,
    this.items = const [],
    this.moreBrowseId,
    this.moreParams,
  });

  final String title;
  final String? subtitle;
  final List<ClientItem> items;
  final String? moreBrowseId;
  final String? moreParams;

  @override
  String toString() => 'ClientSection($title, ${items.length} items)';
}

/// Search results grouped by kind.
class ClientSearchResults {
  const ClientSearchResults({
    this.tracks = const [],
    this.albums = const [],
    this.artists = const [],
    this.playlists = const [],
  });

  static const empty = ClientSearchResults();

  final List<ClientTrack> tracks;
  final List<ClientAlbum> albums;
  final List<ClientArtist> artists;
  final List<ClientPlaylist> playlists;

  bool get isEmpty =>
      tracks.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty;
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Parses "4:59" / "1:02:03" into a [Duration]; null if it does not read.
Duration? parseClockDuration(String? text) {
  if (text == null) return null;
  final t = text.trim();
  if (!RegExp(r'^\d+(:\d{2}){1,2}$').hasMatch(t)) return null;
  var seconds = 0;
  for (final part in t.split(':')) {
    seconds = seconds * 60 + int.parse(part);
  }
  return Duration(seconds: seconds);
}
