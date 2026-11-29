// YouTube Music client over the InnerTube WEB_REMIX JSON API.
//
// Request shapes ported from BitChord's Innertube.kt
// (https://github.com/kushagrasinghx/BitChord, GPL-3.0, same licence as
// NOVA Player). Anonymous only: no cookies, no account, no SAPISID signing.
//
// This is an unofficial, undocumented API. YouTube changes it without notice
// (client versions, renderer names, bot checks), so every call can fail and
// callers must treat failure as "no results", not as a crash. Parsing runs in
// `Isolate.run` because a single browse response is 0.2–2 MB of JSON.

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../data/models/client_models.dart';
import 'ytm_parser.dart';

/// Thrown when InnerTube answers with a non-200 status.
class YtmHttpException implements Exception {
  YtmHttpException(this.endpoint, this.statusCode);
  final String endpoint;
  final int statusCode;
  @override
  String toString() => 'YtmHttpException($endpoint, HTTP $statusCode)';
}

/// Browse ids of the fixed YouTube Music pages.
abstract final class YtmBrowseIds {
  static const home = 'FEmusic_home';
  static const explore = 'FEmusic_explore';
  static const newReleases = 'FEmusic_new_releases';
  static const moodsAndGenres = 'FEmusic_moods_and_genres';
  static const charts = 'FEmusic_charts';
}

class YtmClient {
  YtmClient({
    http.Client? httpClient,
    this.language = 'en',
    this.region,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;

  /// `hl`, e.g. 'en' or 'fa'.
  String language;

  /// `gl`, e.g. 'US'. Null lets YouTube place the request.
  String? region;
  final Duration timeout;

  static const _base = 'https://music.youtube.com/youtubei/v1';
  static const _origin = 'https://music.youtube.com';

  /// Fallback WEB_REMIX version (taken from a capture in Oct 2026). The live
  /// value moves every few days; [_clientVersion] tries to read the current
  /// one from the music.youtube.com shell first.
  static const fallbackClientVersion = '1.20261013.15.00';
  static const _clientId = '67';
  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  String? _version;
  String? _visitorData;
  Future<String>? _versionLookup;

  Future<String> _clientVersion() async {
    if (_version != null) return _version!;
    return _versionLookup ??= () async {
      try {
        final res = await _http
            .get(
              Uri.parse(_origin),
              headers: {'User-Agent': _userAgent, 'Accept-Language': language},
            )
            .timeout(timeout);
        final m = RegExp(
          r'"INNERTUBE_CLIENT_VERSION":"([\d.]+)"',
        ).firstMatch(res.body);
        final v = RegExp(r'"VISITOR_DATA":"([^"]+)"').firstMatch(res.body);
        _visitorData ??= v?.group(1);
        _version = m?.group(1) ?? fallbackClientVersion;
      } catch (_) {
        _version = fallbackClientVersion;
      }
      return _version!;
    }();
  }

  Map<String, dynamic> _context(String version) => {
    'client': {
      'clientName': 'WEB_REMIX',
      'clientVersion': version,
      'hl': language,
      'gl': ?region,
      'visitorData': ?_visitorData,
    },
    'user': {'lockedSafetyMode': false},
    'request': {'useSsl': true},
  };

  /// POSTs to an InnerTube endpoint and returns the raw body.
  Future<String> _post(
    String endpoint,
    Map<String, dynamic> body, {
    Map<String, String> query = const {},
  }) async {
    final version = await _clientVersion();
    final uri = Uri.parse(
      '$_base/$endpoint',
    ).replace(queryParameters: {'prettyPrint': 'false', ...query});
    final payload = jsonEncode({'context': _context(version), ...body});
    final res = await _http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': _userAgent,
            'Accept-Language': language,
            'Origin': _origin,
            'X-Origin': _origin,
            'Referer': '$_origin/',
            'X-YouTube-Client-Name': _clientId,
            'X-YouTube-Client-Version': version,
            'X-Goog-Visitor-Id': ?_visitorData,
          },
          body: payload,
        )
        .timeout(timeout);
    if (res.statusCode != 200) throw YtmHttpException(endpoint, res.statusCode);
    final body8 = utf8.decode(res.bodyBytes);
    if (_visitorData == null) {
      final m = RegExp(r'"visitorData":"([^"]+)"').firstMatch(body8);
      _visitorData = m?.group(1);
    }
    return body8;
  }

  /// Decodes [body] and runs [parse] on it off the UI isolate.
  static Future<T> _parse<T>(
    String body,
    T Function(Map<String, dynamic>) parse,
  ) => Isolate.run(() => parse(jsonDecode(body) as Map<String, dynamic>));

  /// Like [_parse] for parsers that also need the requested id. Static so
  /// the closure sent to the isolate never captures `this` (the http client
  /// is not sendable).
  static Future<T> _parseWithId<T>(
    String body,
    String id,
    T Function(Map<String, dynamic>, String) parse,
  ) => Isolate.run(() => parse(jsonDecode(body) as Map<String, dynamic>, id));

  // ---- Search ---------------------------------------------------------------

  /// Unfiltered ("All") search: top result plus a few of each kind.
  Future<ClientSearchResults> search(String query) async {
    final body = await _post('search', {'query': query});
    return _parse(body, parseSearch);
  }

  Future<List<ClientTrack>> searchSongs(String query) async {
    final body = await _post('search', {
      'query': query,
      'params': YtmSearchParams.songs,
    });
    return _parse(body, _songsOf);
  }

  Future<List<ClientAlbum>> searchAlbums(String query) async {
    final body = await _post('search', {
      'query': query,
      'params': YtmSearchParams.albums,
    });
    return _parse(body, _albumsOf);
  }

  Future<List<ClientArtist>> searchArtists(String query) async {
    final body = await _post('search', {
      'query': query,
      'params': YtmSearchParams.artists,
    });
    return _parse(body, _artistsOf);
  }

  Future<List<ClientPlaylist>> searchPlaylists(String query) async {
    final body = await _post('search', {
      'query': query,
      'params': YtmSearchParams.playlists,
    });
    return _parse(body, _playlistsOf);
  }

  /// Typeahead strings for a half-typed query (cheap; fine per keystroke
  /// after debouncing).
  Future<List<String>> searchSuggestions(String input) async {
    if (input.trim().isEmpty) return const [];
    final body = await _post('music/get_search_suggestions', {'input': input});
    return _parse(body, parseSearchSuggestions);
  }

  // ---- Feed / explore -------------------------------------------------------

  Future<List<ClientSection>> home() => _shelves(YtmBrowseIds.home);
  Future<List<ClientSection>> explore() => _shelves(YtmBrowseIds.explore);
  Future<List<ClientSection>> newReleases() =>
      _shelves(YtmBrowseIds.newReleases);

  Future<List<ClientMood>> moodsAndGenres() async {
    final body = await _post('browse', {
      'browseId': YtmBrowseIds.moodsAndGenres,
    });
    return _parse(body, parseMoodsAndGenres);
  }

  /// The playlists shelf behind one mood/genre tile.
  Future<List<ClientSection>> mood(ClientMood mood) =>
      _shelves(mood.browseId, params: mood.params);

  Future<List<ClientSection>> _shelves(
    String browseId, {
    String? params,
  }) async {
    final body = await _post('browse', {
      'browseId': browseId,
      'params': ?params,
    });
    return _parse(body, parseShelves);
  }

  // ---- Radio ----------------------------------------------------------------

  /// The radio ("watch playlist") YouTube Music would play after [videoId].
  Future<List<ClientTrack>> radio(String videoId) async {
    final body = await _post('next', {
      'videoId': videoId,
      'playlistId': 'RDAMVM$videoId',
      'isAudioOnly': true,
    });
    return _parse(body, parseWatchQueue);
  }

  /// A watch queue started from a playlist (artist mix/shuffle, playlist
  /// radio), optionally seeded with a [videoId].
  Future<List<ClientTrack>> watchPlaylist(
    String playlistId, {
    String? videoId,
    String? params,
  }) async {
    final body = await _post('next', {
      'videoId': ?videoId,
      'playlistId': playlistId,
      'params': ?params,
      'isAudioOnly': true,
    });
    return _parse(body, parseWatchQueue);
  }

  // ---- Browse ---------------------------------------------------------------

  Future<ClientAlbum> album(String browseId) async {
    final body = await _post('browse', {'browseId': browseId});
    return _parseWithId(body, browseId, _albumWithId);
  }

  /// [browseId] may be given with or without the `VL` prefix.
  Future<ClientPlaylist> playlist(String browseId) async {
    final id = browseId.startsWith('VL') ? browseId : 'VL$browseId';
    final body = await _post('browse', {'browseId': id});
    return _parseWithId(body, id, _playlistWithId);
  }

  /// Next page of a playlist's tracks.
  Future<ClientPlaylist> playlistContinuation(String token) async {
    final body = await _post(
      'browse',
      {'continuation': token},
      query: {'ctoken': token, 'continuation': token, 'type': 'next'},
    );
    return _parse(body, _playlistNoId);
  }

  Future<ClientArtist> artist(String browseId) async {
    final body = await _post('browse', {'browseId': browseId});
    return _parseWithId(body, browseId, _artistWithId);
  }

  void close() => _http.close();
}

// Top-level parse entry points: tear-offs of these are sendable to isolates.
List<ClientTrack> _songsOf(Map<String, dynamic> j) => parseSearch(j).tracks;
List<ClientAlbum> _albumsOf(Map<String, dynamic> j) => parseSearch(j).albums;
List<ClientArtist> _artistsOf(Map<String, dynamic> j) => parseSearch(j).artists;
List<ClientPlaylist> _playlistsOf(Map<String, dynamic> j) =>
    parseSearch(j).playlists;
ClientAlbum _albumWithId(Map<String, dynamic> j, String id) =>
    parseAlbumPage(j, browseId: id);
ClientPlaylist _playlistWithId(Map<String, dynamic> j, String id) =>
    parsePlaylistPage(j, browseId: id);
ClientPlaylist _playlistNoId(Map<String, dynamic> j) => parsePlaylistPage(j);
ClientArtist _artistWithId(Map<String, dynamic> j, String id) =>
    parseArtistPage(j, browseId: id);
