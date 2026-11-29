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

  /// Tags [song] as the online track [videoId].
  static void mark(Song song, String videoId) => _videoIds[song] = videoId;

  static String? videoIdOf(Song? song) => song == null ? null : _videoIds[song];

  static bool isOnline(Song? song) => videoIdOf(song) != null;

  /// Placeholder path for an online song whose URL is not resolved yet
  /// (the rest of an online queue). Never loaded as is: [refresher] runs
  /// first.
  static String pendingPath(String videoId) =>
      'https://nova.invalid/yt/$videoId';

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
