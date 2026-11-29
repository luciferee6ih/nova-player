/// Build-time configuration for the online Client engine.
///
/// Nothing secret lives here. The Spotify app uses Authorization Code + PKCE,
/// which has no client secret; the Client ID is public but still comes from
/// the build so forks use their own Spotify app:
///
/// ```
/// flutter run --dart-define=SPOTIFY_CLIENT_ID=xxxxxxxx
/// ```
///
/// With no Client ID the Spotify half of the engine reports itself as
/// unavailable and everything falls back to YouTube Music only.
abstract final class ClientConfig {
  static const String spotifyClientId = String.fromEnvironment(
    'SPOTIFY_CLIENT_ID',
  );

  /// Redirect URI registered on the Spotify app. Must match exactly.
  static const String spotifyRedirectUri = String.fromEnvironment(
    'SPOTIFY_REDIRECT_URI',
    defaultValue: 'novaplayer://spotify-auth',
  );

  /// Scopes needed for playlists, liked songs and track metadata.
  static const List<String> spotifyScopes = [
    'playlist-read-private',
    'playlist-read-collaborative',
    'user-library-read',
  ];

  static bool get spotifyEnabled => spotifyClientId.isNotEmpty;
}
