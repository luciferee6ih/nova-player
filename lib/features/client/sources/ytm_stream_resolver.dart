// Resolves a YouTube videoId to a playable audio-only stream URL.
//
// Uses youtube_explode_dart for the player request and signature handling.
// The WEB_REMIX `player` endpoint itself is not used: without a PO token it
// answers UNPLAYABLE (see BitChord's fixture
// web/fixtures/innertube/player-web-remix-no-potoken.json).
//
// Stream URLs from googlevideo.com are signed and short-lived (they carry an
// `expire=<unix seconds>` query parameter, typically ~6 h). The stream
// repository caches them and re-resolves on expiry or HTTP 403.

import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../data/models/client_models.dart';

/// A resolved, directly playable URL.
class ResolvedStream {
  const ResolvedStream({
    required this.videoId,
    required this.url,
    required this.expiresAt,
    this.bitrate,
    this.mimeType,
    this.codec,
    this.contentLength,
  });

  final String videoId;
  final Uri url;
  final DateTime expiresAt;

  /// Bits per second.
  final int? bitrate;
  final String? mimeType;
  final String? codec;
  final int? contentLength;

  /// Expired, or will within [margin] (so a track never starts on a URL that
  /// dies mid-song).
  bool isExpired({
    DateTime? now,
    Duration margin = const Duration(minutes: 5),
  }) => !(now ?? DateTime.now()).add(margin).isBefore(expiresAt);

  @override
  String toString() =>
      'ResolvedStream($videoId, ${bitrate ?? '?'} bps, $codec, '
      'expires $expiresAt)';
}

/// Reads `expire=` from a googlevideo URL; falls back to [fallback] from now.
DateTime streamExpiry(
  Uri url, {
  DateTime? now,
  Duration fallback = const Duration(hours: 1),
}) {
  final raw = int.tryParse(url.queryParameters['expire'] ?? '');
  if (raw != null && raw > 0) {
    return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
  }
  return (now ?? DateTime.now()).add(fallback);
}

/// Minimal description of an audio-only stream, independent of the
/// extraction library (lets the selection rule be unit-tested).
class AudioCandidate {
  const AudioCandidate({
    required this.url,
    required this.bitrate,
    required this.mimeType,
    this.codec,
    this.contentLength,
    this.isDefaultTrack = true,
  });

  final Uri url;
  final int bitrate;
  final String mimeType;
  final String? codec;
  final int? contentLength;

  /// False for dubbed / alternate-language audio tracks.
  final bool isDefaultTrack;
}

/// Picks the audio stream for [quality].
///
/// * high: highest bitrate.
/// * medium: the stream closest to 128 kbps (ties go to the higher one).
/// * low: lowest bitrate.
///
/// Only default-language tracks are considered when any exist. Opus/WebM and
/// AAC/MP4 are both accepted (mpv plays either); on equal bitrate MP4 wins as
/// the more widely seekable container.
AudioCandidate? pickAudioStream(
  List<AudioCandidate> candidates,
  AudioQuality quality,
) {
  if (candidates.isEmpty) return null;
  final defaults = candidates.where((c) => c.isDefaultTrack).toList();
  final pool = defaults.isEmpty ? List.of(candidates) : defaults;
  int containerRank(AudioCandidate c) => c.mimeType.contains('mp4') ? 1 : 0;
  pool.sort((a, b) {
    final byRate = b.bitrate.compareTo(a.bitrate);
    return byRate != 0 ? byRate : containerRank(b) - containerRank(a);
  });
  switch (quality) {
    case AudioQuality.high:
      return pool.first;
    case AudioQuality.low:
      final lowest = pool.last.bitrate;
      return pool.lastWhere((c) => c.bitrate == lowest);
    case AudioQuality.medium:
      final target = quality.targetBitsPerSecond!;
      AudioCandidate best = pool.first;
      var bestDiff = (best.bitrate - target).abs();
      for (final c in pool.skip(1)) {
        final d = (c.bitrate - target).abs();
        if (d < bestDiff) {
          best = c;
          bestDiff = d;
        }
      }
      return best;
  }
}

/// Anything that can turn a videoId into a playable URL.
abstract interface class AudioStreamResolver {
  Future<ResolvedStream> resolve(String videoId, AudioQuality quality);
  void close();
}

class StreamUnavailableException implements Exception {
  StreamUnavailableException(this.videoId, [this.cause]);
  final String videoId;
  final Object? cause;
  @override
  String toString() => 'StreamUnavailableException($videoId: $cause)';
}

/// youtube_explode_dart-backed resolver. Not unit-tested (needs network).
class YoutubeExplodeResolver implements AudioStreamResolver {
  YoutubeExplodeResolver({yt.YoutubeExplode? client})
    : _yt = client ?? yt.YoutubeExplode();

  final yt.YoutubeExplode _yt;

  /// Client sets tried in order. The library default first, then clients
  /// that have historically worked without a PO token. Which one works
  /// changes with YouTube's rollouts.
  static final List<List<yt.YoutubeApiClient>?> _attempts = [
    null,
    [yt.YoutubeApiClient.androidVr],
    [yt.YoutubeApiClient.ios],
  ];

  @override
  Future<ResolvedStream> resolve(String videoId, AudioQuality quality) async {
    Object? lastError;
    for (final clients in _attempts) {
      try {
        final manifest = await _yt.videos.streamsClient.getManifest(
          videoId,
          ytClients: clients,
        );
        final candidates = [
          for (final s in manifest.audioOnly)
            AudioCandidate(
              url: s.url,
              bitrate: s.bitrate.bitsPerSecond,
              mimeType: s.codec.mimeType,
              codec: s.audioCodec,
              contentLength: s.size.totalBytes,
              isDefaultTrack: s.audioTrack?.audioIsDefault ?? true,
            ),
        ];
        final pick = pickAudioStream(candidates, quality);
        if (pick == null) {
          lastError = 'no audio-only streams';
          continue;
        }
        return ResolvedStream(
          videoId: videoId,
          url: pick.url,
          expiresAt: streamExpiry(pick.url),
          bitrate: pick.bitrate,
          mimeType: pick.mimeType,
          codec: pick.codec,
          contentLength: pick.contentLength,
        );
      } catch (e) {
        lastError = e;
      }
    }
    throw StreamUnavailableException(videoId, lastError);
  }

  @override
  void close() => _yt.close();
}
