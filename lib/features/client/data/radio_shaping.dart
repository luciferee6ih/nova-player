// Shapes a YouTube Music radio into the queue NOVA plays: the same song
// once (by normalized artist + title, across uploads), at most a few songs
// per artist, and the same artist not back to back. YouTube Music's own
// order is kept as the score, so its picks still lead.

import 'models/client_models.dart';
import 'radio_queue_builder.dart';

final RegExp _remix = RegExp(r'remix|ریمیکس|ریمکس', caseSensitive: false);

/// The seed first, then [radio] filtered and spread out by
/// [buildRadioQueue]. Tracks the builder drops are left out.
List<ClientTrack> shapeRadioQueue(
  ClientTrack seed,
  List<ClientTrack> radio, {
  int maxPerArtist = 4,
  int minArtistGap = 2,
}) {
  final byId = <String, ClientTrack>{};
  final candidates = <QueueCandidate>[];
  final n = radio.length;
  for (var i = 0; i < n; i++) {
    final t = radio[i];
    final id = t.key;
    if (byId.containsKey(id)) continue;
    byId[id] = t;
    candidates.add(
      QueueCandidate(
        id: id,
        title: t.title,
        artist: t.primaryArtist,
        durationMs: t.duration?.inMilliseconds ?? 0,
        isRemix: _remix.hasMatch(t.title),
        score: n <= 1 ? 1 : 1 - i / n,
      ),
    );
  }
  final queue = buildRadioQueue(
    seed: QueueCandidate(
      id: seed.key,
      title: seed.title,
      artist: seed.primaryArtist,
    ),
    candidates: candidates,
    maxLength: candidates.length + 1,
    maxPerArtist: maxPerArtist,
    minArtistGap: minArtistGap,
  );
  return [seed, for (final c in queue.skip(1)) byId[c.id]!];
}
