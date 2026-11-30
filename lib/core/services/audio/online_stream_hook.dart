import 'package:nova_player/features/library/domain/models/models.dart';

/// Lets the playback queue hold online (YouTube) songs without the player
/// knowing about the Client engine.
///
/// An online song is a plain [Song] whose `path` is its current stream URL,
/// tagged here with its YouTube video id. Stream URLs are signed and expire
/// (a few hours), so before such a song loads the player asks [refresher]
/// for a valid URL, which may rewrite `song.path` in place (the same object
/// stays in the queue, so queue lookups by path keep working). After a
/// stream error (403/410 from an expired URL) the player asks again with
/// `force: true` once and resumes where it was.
///
/// Online songs never go into the library database.
abstract final class OnlineStreamHook {
  static final Expando<String> _videoIds = Expando<String>('nova.ytVideoId');
  static final Expando<String> _pendingMatch = Expando<String>(
    'nova.pendingMatch',
  );

  /// Tags [song] as the online track [videoId] (and ends a pending match).
  static void mark(Song song, String videoId) {
    _videoIds[song] = videoId;
    _pendingMatch[song] = null;
  }

  /// [song] now plays a direct (non-YouTube) URL: ends a pending match.
  static void markDirect(Song song) {
    _videoIds[song] = null;
    _pendingMatch[song] = null;
  }

  /// Tags [song] as an online track that has no YouTube id yet (a Spotify
  /// row, a trending title): [refresher] finds its match right before it
  /// loads, then [mark]s it. [key] is the track's stable key.
  static void markPendingMatch(Song song, String key) =>
      _pendingMatch[song] = key;

  /// The key of a still unmatched online song, null otherwise.
  static String? pendingMatchOf(Song? song) =>
      song == null ? null : _pendingMatch[song];

  /// The YouTube id of an online song; null for local songs and for online
  /// songs that are not matched yet.
  static String? videoIdOf(Song? song) => song == null ? null : _videoIds[song];

  static bool isOnline(Song? song) =>
      videoIdOf(song) != null || pendingMatchOf(song) != null;

  /// Placeholder path for an online song whose URL is not resolved yet
  /// (the rest of an online queue). Never loaded as is: [refresher] runs
  /// first.
  static String pendingPath(String videoId) =>
      'https://nova.invalid/yt/$videoId';

  /// Placeholder path of a song still waiting for its YouTube match. Unique
  /// per track [key], so queue lookups by path keep telling rows apart.
  static String pendingMatchPath(String key) =>
      'https://nova.invalid/match/${Uri.encodeComponent(key)}';

  /// Installed by the Client engine (client_playback.dart). Returns false
  /// when no playable stream could be found.
  static Future<bool> Function(Song song, {bool force})? refresher;

  /// Makes sure [song] carries a valid stream URL. True for local songs.
  static Future<bool> ensureFresh(Song song, {bool force = false}) async {
    if (!isOnline(song)) return true;
    final r = refresher;
    if (r == null) return !song.path.startsWith('https://nova.invalid/');
    try {
      return await r(song, force: force);
    } catch (_) {
      return false;
    }
  }
}
