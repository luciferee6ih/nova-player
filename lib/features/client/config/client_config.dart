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
/// The build value is only a default: a Client ID the user enters on the
/// Connect Spotify screen (each user needs their own while the Spotify app
/// is in Development Mode) is stored locally and overrides it at runtime
/// (see `spotifyClientIdProvider`). With neither, the Spotify half of the
/// engine reports itself as unavailable and everything falls back to
/// YouTube Music only.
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

  /// Base URL of the NOVA Worker (weekly stars / "Top of the week"), e.g.
  /// `https://nova-trends.<account>.workers.dev`. Empty hides the feature.
  static const String novaApiBase = String.fromEnvironment('NOVA_API_BASE');

  /// Shared app key sent as `X-Nova-Key`. Not a secret (it ships in the
  /// APK); it only keeps casual scripts off the Worker.
  static const String novaAppKey = String.fromEnvironment('NOVA_APP_KEY');

  static bool get starsEnabled => novaApiBase.trim().isNotEmpty;
}
