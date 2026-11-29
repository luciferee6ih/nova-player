// Spotify Web API client (metadata only: Spotify audio is never streamed).
//
// Written against the API as it stands after Spotify's February 2026
// Development Mode changes:
//   * playlist contents come from GET /playlists/{id}/items, rows carry the
//     track under `item` (the old `track` key survives as a boolean);
//     contents are only returned for playlists the user owns or collaborates
//     on (others answer 403 / no items);
//   * GET /search `limit` max is 10, so search pages by offset;
//   * batch GET /tracks is gone, single GET /tracks/{id} remains;
//   * track `external_ids.isrc` was removed then restored (March 2026), so it
//     is read when present and never required.
// The app owner needs Spotify Premium and Development Mode apps allow 5
// users; see the report / README for what that means for NOVA.

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../data/models/client_models.dart';
import 'spotify_auth.dart';

class SpotifyApiException implements Exception {
  SpotifyApiException(this.path, this.statusCode, [this.body]);
  final String path;
  final int statusCode;
  final String? body;
  @override
  String toString() => 'SpotifyApiException($path, HTTP $statusCode)';
}

class SpotifyNotSignedIn implements Exception {
  @override
  String toString() => 'SpotifyNotSignedIn';
}

class SpotifyDisabled implements Exception {
  @override
  String toString() => 'SpotifyDisabled (no SPOTIFY_CLIENT_ID)';
}

// ---- Parsing (pure, isolate-safe) ------------------------------------------

String? _bestImage(Object? images) {
  if (images is! List || images.isEmpty) return null;
  // Spotify lists the widest image first.
  final first = images.first;
  return first is Map ? first['url'] as String? : null;
}

List<ClientArtistRef> _artists(Object? list) => [
  if (list is List)
    for (final a in list)
      if (a is Map && a['name'] is String)
        ClientArtistRef(a['name'] as String, spotifyId: a['id'] as String?),
];

/// One Spotify track object (search result, playlist item, saved track).
/// Returns null for local files, episodes and unavailable rows.
ClientTrack? parseSpotifyTrack(Object? json) {
  if (json is! Map) return null;
  if (json['type'] != null && json['type'] != 'track') return null;
  if (json['is_local'] == true) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! String || name is! String || name.isEmpty) return null;
  final album = json['album'];
  final ext = json['external_ids'];
  final ms = json['duration_ms'];
  return ClientTrack(
    title: name,
    artists: _artists(json['artists']),
    album: album is Map ? album['name'] as String? : null,
    albumId: album is Map ? album['id'] as String? : null,
    duration: ms is num ? Duration(milliseconds: ms.toInt()) : null,
    artworkUrl: album is Map ? _bestImage(album['images']) : null,
    spotifyTrackId: id,
    isrc: ext is Map ? (ext['isrc'] as String?)?.toUpperCase() : null,
    isExplicit: json['explicit'] == true,
    source: ClientSource.spotify,
  );
}

/// A page of playlist items / saved tracks: `{items: [{item|track: {...}}]}`.
SpotifyPage<ClientTrack> parseSpotifyTrackPage(Map<String, dynamic> json) {
  final rows = json['items'];
  final out = <ClientTrack>[];
  if (rows is List) {
    for (final row in rows) {
      if (row is! Map) continue;
      // New shape: `item`; legacy shape: `track` (now a boolean on new rows).
      final obj = row['item'] is Map ? row['item'] : row['track'];
      final t = parseSpotifyTrack(obj);
      if (t != null) out.add(t);
    }
  }
  return SpotifyPage(
    out,
    next: json['next'] as String?,
    total: (json['total'] as num?)?.toInt(),
  );
}

ClientPlaylist? parseSpotifyPlaylist(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! String || name is! String) return null;
  final owner = json['owner'];
  final items = json['items'] ?? json['tracks'];
  return ClientPlaylist(
    title: name,
    subtitle: json['description'] as String?,
    owner: owner is Map ? owner['display_name'] as String? : null,
    artworkUrl: _bestImage(json['images']),
    spotifyPlaylistId: id,
    trackCount: items is Map ? (items['total'] as num?)?.toInt() : null,
    source: ClientSource.spotify,
  );
}

SpotifyPage<ClientPlaylist> parseSpotifyPlaylistPage(
  Map<String, dynamic> json,
) {
  final rows = json['items'];
  return SpotifyPage(
    [
      if (rows is List)
        for (final r in rows) ?parseSpotifyPlaylist(r),
    ],
    next: json['next'] as String?,
    total: (json['total'] as num?)?.toInt(),
  );
}

/// GET /search?type=track response.
SpotifyPage<ClientTrack> parseSpotifySearch(Map<String, dynamic> json) {
  final tracks = json['tracks'];
  if (tracks is! Map<String, dynamic>) return const SpotifyPage([]);
  final rows = tracks['items'];
  return SpotifyPage(
    [
      if (rows is List)
        for (final r in rows) ?parseSpotifyTrack(r),
    ],
    next: tracks['next'] as String?,
    total: (tracks['total'] as num?)?.toInt(),
  );
}

class SpotifyPage<T> {
  const SpotifyPage(this.items, {this.next, this.total});
  final List<T> items;
  final String? next;
  final int? total;
}

ClientTrack? _trackFromJson(Map<String, dynamic> j) => parseSpotifyTrack(j);

/// Decodes and parses [body] on a background isolate. Top-level so the
/// closure never captures a client instance (http clients are not sendable).
Future<T> _parseOff<T>(String body, T Function(Map<String, dynamic>) parse) =>
    Isolate.run(() => parse(jsonDecode(body) as Map<String, dynamic>));

// ---- Client -----------------------------------------------------------------

class SpotifyClient {
  SpotifyClient({
    required this.auth,
    required this.tokenStore,
    http.Client? httpClient,
    this.maxPages = 50,
  }) : _http = httpClient ?? http.Client();

  final SpotifyAuth auth;
  final SpotifyTokenStore tokenStore;
  final http.Client _http;

  /// Upper bound on pages followed for one list (protects against loops).
  final int maxPages;

  static const _api = 'https://api.spotify.com/v1';

  bool get isEnabled => auth.isConfigured;

  Future<bool> get isSignedIn async => (await tokenStore.read()) != null;

  /// Completes sign-in from the redirect URI the browser came back with.
  Future<void> completeSignIn({
    required Uri redirect,
    required PkcePair pkce,
    required String state,
  }) async {
    final code = auth.codeFromRedirect(redirect, expectedState: state);
    final token = await auth.exchangeCode(code: code, verifier: pkce.verifier);
    await tokenStore.write(token);
  }

  Future<void> signOut() => tokenStore.clear();

  Future<String> _accessToken() async {
    if (!isEnabled) throw SpotifyDisabled();
    var token = await tokenStore.read();
    if (token == null) throw SpotifyNotSignedIn();
    if (token.isExpired()) {
      token = await auth.refresh(token);
      await tokenStore.write(token);
    }
    return token.accessToken;
  }

  Future<String> _get(String pathOrUrl, {bool retried = false}) async {
    final uri = pathOrUrl.startsWith('http')
        ? Uri.parse(pathOrUrl)
        : Uri.parse('$_api$pathOrUrl');
    final res = await _http.get(
      uri,
      headers: {'Authorization': 'Bearer ${await _accessToken()}'},
    );
    if (res.statusCode == 401 && !retried) {
      // Token revoked or clock skew: force one refresh and retry once.
      final t = await tokenStore.read();
      if (t != null && t.refreshToken != null) {
        await tokenStore.write(await auth.refresh(t));
        return _get(pathOrUrl, retried: true);
      }
    }
    if (res.statusCode == 429 && !retried) {
      final wait = int.tryParse(res.headers['retry-after'] ?? '') ?? 1;
      await Future<void>.delayed(Duration(seconds: wait.clamp(1, 30)));
      return _get(pathOrUrl, retried: true);
    }
    if (res.statusCode != 200) {
      throw SpotifyApiException(uri.path, res.statusCode, res.body);
    }
    return utf8.decode(res.bodyBytes);
  }

  Future<List<T>> _allPages<T>(
    String first,
    SpotifyPage<T> Function(Map<String, dynamic>) parse,
  ) async {
    final out = <T>[];
    String? next = first;
    for (var i = 0; next != null && i < maxPages; i++) {
      final body = await _get(next);
      final page = await _parseOff(body, parse);
      out.addAll(page.items);
      next = page.next;
    }
    return out;
  }

  /// The signed-in user's playlists (owned and followed).
  Future<List<ClientPlaylist>> userPlaylists() =>
      _allPages('/me/playlists?limit=50', parseSpotifyPlaylistPage);

  /// Tracks of a playlist. Only works for playlists the user owns or
  /// collaborates on (Spotify returns 403 otherwise).
  Future<List<ClientTrack>> playlistTracks(String playlistId) => _allPages(
    '/playlists/${Uri.encodeComponent(playlistId)}/items?limit=50',
    parseSpotifyTrackPage,
  );

  /// The user's Liked Songs.
  Future<List<ClientTrack>> likedSongs() =>
      _allPages('/me/tracks?limit=50', parseSpotifyTrackPage);

  /// Track search. Development Mode caps `limit` at 10, so [count] results
  /// are fetched in pages of 10.
  Future<List<ClientTrack>> searchTracks(String query, {int count = 20}) async {
    final out = <ClientTrack>[];
    for (var offset = 0; offset < count; offset += 10) {
      final q = Uri.encodeQueryComponent(query);
      final body = await _get(
        '/search?q=$q&type=track&limit=10&offset=$offset',
      );
      final page = await _parseOff(body, parseSpotifySearch);
      out.addAll(page.items);
      if (page.next == null || page.items.isEmpty) break;
    }
    return out;
  }

  /// Full metadata for one track, including ISRC when Spotify provides it.
  Future<ClientTrack?> track(String trackId) async {
    final body = await _get('/tracks/${Uri.encodeComponent(trackId)}');
    return _parseOff(body, _trackFromJson);
  }

  /// The signed-in account's display name and picture (`GET /me`).
  /// Needs no extra scope; the response is tiny, so it is parsed inline.
  Future<SpotifyProfile> me() async {
    final body = await _get('/me');
    return SpotifyProfile.fromJson(jsonDecode(body) as Map<String, dynamic>);
  }

  void close() => _http.close();
}

/// Who is signed in, for the Connect Spotify screen.
class SpotifyProfile {
  const SpotifyProfile({required this.displayName, this.imageUrl});

  final String displayName;
  final String? imageUrl;

  factory SpotifyProfile.fromJson(Map<String, dynamic> json) {
    final images = json['images'];
    String? image;
    if (images is List && images.isNotEmpty) {
      final first = images.first;
      if (first is Map && first['url'] is String) {
        image = first['url'] as String;
      }
    }
    final name = json['display_name'];
    return SpotifyProfile(
      displayName: name is String && name.trim().isNotEmpty
          ? name.trim()
          : (json['id'] as String? ?? 'Spotify'),
      imageUrl: image,
    );
  }
}
