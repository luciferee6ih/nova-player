// Fake MrTehran data shaped like the Worker's /v1/mrt/* answers.

const _cdn = 'https://cdnmrtehran.ir/media/';

Map<String, Object?> mrtTrackJson(
  String id,
  String title,
  String artist, {
  int duration = 214,
  String? art,
}) => {
  'id': id,
  'albumId': null,
  'releaseDate': '2026-11-20 18:00:00',
  'artist': artist,
  'title': title,
  'albumArtist': null,
  'albumTitle': null,
  'artwork': '${_cdn}images/${art ?? id}.jpg',
  'thumbnail': '${_cdn}images/${art ?? id}_thumb.jpg',
  'audio': '${_cdn}mp3s/$id.mp3',
  'duration': duration,
  'plays': 120345,
  'likes': 2210,
};

Map<String, Object?> mrtPlaylistJson(String id, String name) => {
  'id': id,
  'name': name,
  'thumbnail': '${_cdn}genremood/$id.jpg',
  'followers': 6807,
};

final mrtHomeJson = <String, Object?>{
  'shelves': [
    {
      'id': 'slider',
      'kind': 'tracks',
      'tracks': [
        mrtTrackJson('S1', 'Gel Gel', 'Farzad Farzin & Mustafa Ceceli'),
        mrtTrackJson('S2', 'Bikhiyale Donya', 'Mohsen Chavoshi'),
        mrtTrackJson('S3', 'Ghalbe Man', 'Shadmehr Aghili'),
      ],
    },
    {
      'id': 'newTracks',
      'kind': 'tracks',
      'tracks': [
        mrtTrackJson('N1', 'Baroon', 'Reza Bahram'),
        mrtTrackJson('N2', 'Delam Tange', 'Mohsen Yeganeh'),
        mrtTrackJson('N3', 'Khodahafez', 'Sirvan Khosravi'),
        mrtTrackJson('N4', 'Paeiz', 'Hamed Homayoun'),
        mrtTrackJson('N5', 'Setareh', 'Ehsan Khajeh Amiri'),
        mrtTrackJson('N6', 'Bi To', 'Masoud Sadeghloo'),
        mrtTrackJson('N7', 'Mahe Man', 'Behnam Bani'),
        mrtTrackJson('N8', 'Royaye Shirin', 'Mohammad Alizadeh'),
      ],
    },
    {
      'id': 'weeklyTopSongs',
      'kind': 'tracks',
      'tracks': [
        mrtTrackJson('W1', 'Delbar', 'Ali Yasini'),
        mrtTrackJson('W2', 'Asheghane', 'Macan Band'),
        mrtTrackJson('W3', 'Shabe Akhar', 'Mehrad Hidden'),
        mrtTrackJson('W4', 'Ey Jan', 'Hojat Ashrafzadeh'),
      ],
    },
    {
      'id': 'topPlaylists',
      'kind': 'playlists',
      'playlists': [
        mrtPlaylistJson('Pl1', 'Concert Live'),
        mrtPlaylistJson('Pl2', 'Kermanshahi'),
        mrtPlaylistJson('Pl3', 'Aban 1405'),
      ],
    },
  ],
};

final mrtSearchJson = <String, Object?>{
  'tracks': [
    mrtTrackJson('Q1', 'Delam Tange', 'Mohsen Yeganeh'),
    mrtTrackJson('Q2', 'Behet Ghol Midam', 'Mohsen Yeganeh'),
    mrtTrackJson('Q3', 'Nashenas', 'Mohsen Yeganeh'),
  ],
  'artists': [
    {
      'id': 'Ar1',
      'name': 'Mohsen Yeganeh',
      'wallpaper': '${_cdn}images/ar1.jpg',
      'followers': 154000,
    },
    {'id': 'Ar2', 'name': 'Reza Bahram', 'wallpaper': '${_cdn}images/ar2.jpg'},
  ],
  'albums': [
    {
      'id': 'Al1',
      'title': 'Nashenas',
      'artist': 'Mohsen Yeganeh',
      'artwork': '${_cdn}images/al1.jpg',
      'tracksCount': 9,
    },
  ],
  'playlists': [mrtPlaylistJson('Pl7', 'Best of Yeganeh')],
};

final mrtArtistJson = <String, Object?>{
  'artist': {
    'id': 'Ar1',
    'name': 'Mohsen Yeganeh',
    'wallpaper': '${_cdn}images/ar1.jpg',
    'followers': 154000,
    'totalPlays': 98000000,
    'totalLikes': 400000,
  },
  'topSongs': [
    mrtTrackJson('T1', 'Delam Tange', 'Mohsen Yeganeh'),
    mrtTrackJson('T2', 'Behet Ghol Midam', 'Mohsen Yeganeh'),
    mrtTrackJson('T3', 'Nashenas', 'Mohsen Yeganeh'),
    mrtTrackJson('T4', 'Ghalbe Tanha', 'Mohsen Yeganeh'),
  ],
  'singles': [mrtTrackJson('T5', 'Rahat Nemizaram', 'Mohsen Yeganeh')],
  'albums': [
    {
      'id': 'Al1',
      'title': 'Nashenas',
      'artist': 'Mohsen Yeganeh',
      'artwork': '${_cdn}images/al1.jpg',
    },
  ],
  'playlists': [mrtPlaylistJson('Pl7', 'Best of Yeganeh')],
  'similarArtists': [
    {'id': 'Ar2', 'name': 'Reza Bahram', 'wallpaper': '${_cdn}images/ar2.jpg'},
  ],
};

Map<String, Object?> mrtPlaylistPageJson() => {
  'page': 1,
  'playlist': mrtPlaylistJson('Pl1', 'Concert Live'),
  'tracks': [
    mrtTrackJson('P1', 'Ghalbe Man (Live)', 'Shadmehr Aghili', duration: 312),
    mrtTrackJson('P2', 'Baroon (Live)', 'Reza Bahram', duration: 287),
    mrtTrackJson('P3', 'Bi To (Live)', 'Masoud Sadeghloo', duration: 254),
    mrtTrackJson('P4', 'Mahe Man (Live)', 'Behnam Bani', duration: 241),
  ],
  'end': true,
};
