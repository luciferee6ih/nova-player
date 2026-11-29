import 'dart:isolate';

import '../data/models/client_models.dart';
import '../sources/track_matcher.dart';

/// Fuzzy identity of a track: normalised title (without spaces) + version
/// markers + normalised primary artist. Durations are compared separately
/// (±3 s, exact), never bucketed into the key.
String fuzzyTrackKey(ClientTrack t) {
  final title = TrackNormalizer.parseTitle(t.title);
  final versions = (title.versions.toList()..sort()).join(',');
  final names = TrackNormalizer.artistNames(t.primaryArtist);
  final artist = names.isEmpty ? '' : names.first.replaceAll(' ', '');
  return '${title.compact}|$versions|$artist';
}

bool _durationsClose(Duration? a, Duration? b) =>
    a == null ||
    b == null ||
    (a - b).inMilliseconds.abs() <=
        TrackScorer.durationTolerance.inMilliseconds;

/// Combines two records of the same recording. Spotify contributes its
/// metadata (ids, ISRC, album, artwork), YouTube contributes the playable
/// videoId; a track with both becomes [ClientSource.hybrid].
ClientTrack mergePair(ClientTrack a, ClientTrack b) {
  final sp = a.spotifyTrackId != null ? a : (b.spotifyTrackId != null ? b : a);
  final other = identical(sp, a) ? b : a;
  final videoId = a.ytVideoId ?? b.ytVideoId;
  final spotifyId = a.spotifyTrackId ?? b.spotifyTrackId;
  final source = videoId != null && spotifyId != null
      ? ClientSource.hybrid
      : (videoId != null ? ClientSource.ytm : ClientSource.spotify);
  // Prefer the catalogue (ATV) upload's videoId over a music video's.
  String? bestVideo = videoId;
  if (a.ytVideoId != null && b.ytVideoId != null) {
    bestVideo = (a.isVideo && !b.isVideo) ? b.ytVideoId : a.ytVideoId;
  }
  return ClientTrack(
    title: sp.title,
    artists: sp.artists.isNotEmpty ? sp.artists : other.artists,
    album: sp.album ?? other.album,
    albumId: sp.albumId ?? other.albumId,
    duration: sp.duration ?? other.duration,
    artworkUrl: sp.artworkUrl ?? other.artworkUrl,
    ytVideoId: bestVideo,
    spotifyTrackId: spotifyId,
    isrc: a.isrc ?? b.isrc,
    isExplicit: a.isExplicit || b.isExplicit,
    isVideo: bestVideo == null
        ? false
        : (bestVideo == a.ytVideoId ? a.isVideo : b.isVideo),
    source: source,
  );
}

/// Removes duplicates while keeping first-seen order: first by ISRC, then
/// by exact videoId / Spotify id, then by [fuzzyTrackKey] with runtimes
/// within ±3 s. Pure; see [dedupeTracksInIsolate].
List<ClientTrack> dedupeTracks(List<ClientTrack> input) {
  final out = <ClientTrack>[];
  final byIsrc = <String, int>{};
  final byId = <String, int>{};
  final byFuzzy = <String, List<int>>{};

  void index(int i) {
    final t = out[i];
    if (t.isrc != null) byIsrc[t.isrc!.toUpperCase()] = i;
    if (t.ytVideoId != null) byId['yt:${t.ytVideoId}'] = i;
    if (t.spotifyTrackId != null) byId['sp:${t.spotifyTrackId}'] = i;
    final k = fuzzyTrackKey(t);
    final list = byFuzzy.putIfAbsent(k, () => []);
    if (!list.contains(i)) list.add(i);
  }

  for (final t in input) {
    int? hit;
    if (t.isrc != null) hit = byIsrc[t.isrc!.toUpperCase()];
    hit ??= t.ytVideoId != null ? byId['yt:${t.ytVideoId}'] : null;
    hit ??= t.spotifyTrackId != null ? byId['sp:${t.spotifyTrackId}'] : null;
    if (hit == null) {
      final candidates = byFuzzy[fuzzyTrackKey(t)];
      if (candidates != null) {
        for (final i in candidates) {
          final o = out[i];
          // Two different ISRCs are two different recordings.
          if (o.isrc != null &&
              t.isrc != null &&
              o.isrc!.toUpperCase() != t.isrc!.toUpperCase()) {
            continue;
          }
          // Two different ids from the same catalogue are kept apart.
          if (o.spotifyTrackId != null &&
              t.spotifyTrackId != null &&
              o.spotifyTrackId != t.spotifyTrackId) {
            continue;
          }
          if (_durationsClose(o.duration, t.duration)) {
            hit = i;
            break;
          }
        }
      }
    }
    if (hit == null) {
      out.add(t);
      index(out.length - 1);
    } else {
      out[hit] = mergePair(out[hit], t);
      index(hit);
    }
  }
  return out;
}

/// [dedupeTracks] on a background isolate (merging hundreds of tracks with
/// normalisation is too slow for the UI thread).
Future<List<ClientTrack>> dedupeTracksInIsolate(List<ClientTrack> input) =>
    input.length < 2
    ? Future.value(List.of(input))
    : Isolate.run(() => dedupeTracks(input));
