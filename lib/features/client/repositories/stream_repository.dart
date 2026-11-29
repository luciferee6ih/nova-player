import 'dart:async';

import '../data/models/client_models.dart';
import '../sources/track_matcher.dart';
import '../sources/ytm_stream_resolver.dart';
import 'lru_cache.dart';

/// HTTP failure reported by whoever consumed a stream URL (the player, a
/// range probe). 403/410 mean the signed URL is dead and must be re-resolved.
class StreamHttpException implements Exception {
  StreamHttpException(this.statusCode);
  final int statusCode;
  bool get isUrlDead => statusCode == 403 || statusCode == 410;
  @override
  String toString() => 'StreamHttpException($statusCode)';
}

class TrackNotPlayable implements Exception {
  TrackNotPlayable(this.track);
  final ClientTrack track;
  @override
  String toString() => 'TrackNotPlayable(${track.title})';
}

/// Resolves playable URLs for client tracks, with an LRU memory cache and
/// expiry handling.
class StreamRepository {
  StreamRepository({
    required AudioStreamResolver resolver,
    TrackMatcher? matcher,
    int cacheSize = 64,
    DateTime Function()? clock,
  }) : _resolver = resolver,
       _matcher = matcher,
       _cache = LruCache(cacheSize),
       _now = clock ?? DateTime.now;

  final AudioStreamResolver _resolver;
  final TrackMatcher? _matcher;
  final LruCache<String, ResolvedStream> _cache;
  final DateTime Function() _now;
  final Map<String, Future<ResolvedStream>> _inFlight = {};

  static String _key(String videoId, AudioQuality q) => '$videoId|${q.name}';

  int get cachedCount => _cache.length;

  /// A valid URL for [videoId], from cache when it has not expired.
  Future<ResolvedStream> resolve(
    String videoId,
    AudioQuality quality, {
    bool forceRefresh = false,
  }) {
    final key = _key(videoId, quality);
    if (!forceRefresh) {
      final cached = _cache.get(key);
      if (cached != null && !cached.isExpired(now: _now())) {
        return Future.value(cached);
      }
      final pending = _inFlight[key];
      if (pending != null) return pending;
    }
    _cache.remove(key);
    late final Future<ResolvedStream> f;
    f = _resolver
        .resolve(videoId, quality)
        .then((s) {
          _cache.put(key, s);
          return s;
        })
        .whenComplete(() {
          if (identical(_inFlight[key], f)) _inFlight.remove(key);
        });
    _inFlight[key] = f;
    return f;
  }

  /// Resolves a [ClientTrack]: Spotify-only tracks are matched to YouTube
  /// first. Returns the (possibly hybrid) track alongside its stream.
  Future<(ClientTrack, ResolvedStream)> resolveTrack(
    ClientTrack track,
    AudioQuality quality,
  ) async {
    var playable = track;
    if (!playable.isPlayable) {
      final matched = await _matcher?.match(track);
      if (matched == null || !matched.isPlayable) {
        throw TrackNotPlayable(track);
      }
      playable = matched;
    }
    return (playable, await resolve(playable.ytVideoId!, quality));
  }

  /// Drops cached URLs for [videoId] (all qualities).
  void invalidate(String videoId) {
    for (final q in AudioQuality.values) {
      _cache.remove(_key(videoId, q));
    }
  }

  /// Runs [use] with a URL and, if it fails with an expired/forbidden URL
  /// (403/410) or the URL is already past expiry, re-resolves once and
  /// retries.
  Future<T> withStream<T>(
    String videoId,
    AudioQuality quality,
    Future<T> Function(ResolvedStream stream) use,
  ) async {
    final first = await resolve(videoId, quality);
    try {
      return await use(first);
    } on StreamHttpException catch (e) {
      if (!e.isUrlDead) rethrow;
      invalidate(videoId);
      final fresh = await resolve(videoId, quality, forceRefresh: true);
      return use(fresh);
    }
  }

  void close() => _resolver.close();
}
