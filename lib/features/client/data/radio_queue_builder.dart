import 'dart:typed_data';

class QueueCandidate {
  const QueueCandidate({
    required this.id,
    required this.title,
    required this.artist,
    this.durationMs = 0,
    this.isRemix = false,
    this.score = 0,
  });

  final String id; // unique per source, e.g. yt:abc or sp:xyz
  final String title;
  final String artist; // primary artist, may be empty
  final int durationMs; // 0 if unknown
  final bool isRemix;
  final double score; // 0..1, higher is better
}

final RegExp _bracketedContentRegex = RegExp(
  r'\([^()]*\)|\[[^\[\]]*\]|\{[^{}]*\}',
);

// Arabic harakat U+064B..U+0652 and U+0670
final RegExp _harakatRegex = RegExp(r'[\u064B-\u0652\u0670]');

// ZWNJ (U+200C) and ZWJ (U+200D)
final RegExp _zeroWidthJoinersRegex = RegExp(r'[\u200C\u200D]');

// Keep ASCII letters/digits, Persian/Arabic letters/digits, and whitespace
final RegExp _punctuationRegex = RegExp(
  r'[^a-z0-9\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\s]',
);

final RegExp _multiSpaceRegex = RegExp(r'\s+');

String normalizeQueueKey(String s) {
  if (s.isEmpty) {
    return '';
  }

  var text = s.toLowerCase();

  // Remove nested or flat (), [], {} bracketed segments iteratively
  while (true) {
    final next = text.replaceAll(_bracketedContentRegex, ' ');
    if (next == text) {
      break;
    }
    text = next;
  }

  // Remove Arabic harakat
  text = text.replaceAll(_harakatRegex, '');

  // Map Arabic ي (U+064A) -> Persian ی (U+06CC) and Arabic ك (U+0643) -> Persian ک (U+06A9)
  text = text
      .replaceAll('\u064A', '\u06CC')
      .replaceAll('\u0643', '\u06A9');

  // Remove ZWNJ and ZWJ
  text = text.replaceAll(_zeroWidthJoinersRegex, '');

  // Remove punctuation
  text = text.replaceAll(_punctuationRegex, ' ');

  // Collapse spaces and trim
  return text.replaceAll(_multiSpaceRegex, ' ').trim();
}

List<QueueCandidate> buildRadioQueue({
  required QueueCandidate seed,
  required List<QueueCandidate> candidates,
  int maxLength = 50,
  int maxPerArtist = 3,
  int minArtistGap = 2,
  bool allowRemixes = true,
  Set<String> recentlyPlayedIds = const {},
}) {
  if (maxLength <= 0) {
    return const [];
  }

  final queue = <QueueCandidate>[seed];
  if (maxLength == 1 || candidates.isEmpty) {
    return queue;
  }

  final seedNormArtist = normalizeQueueKey(seed.artist);
  final seedNormTitle = normalizeQueueKey(seed.title);
  final seedDedupKey = '$seedNormArtist|$seedNormTitle';

  // Deduplicate by normalizeQueueKey(artist) + '|' + normalizeQueueKey(title)
  // Keep higher score; on a tie keep the earlier one.
  final dedupedMap = <String, ({QueueCandidate candidate, int originalIndex})>{};

  for (var i = 0; i < candidates.length; i++) {
    final item = candidates[i];

    // Rule 2: drop candidates whose id equals seed.id or is in recentlyPlayedIds
    if (item.id == seed.id || recentlyPlayedIds.contains(item.id)) {
      continue;
    }

    // Rule 4: if allowRemixes is false, drop isRemix candidates
    if (!allowRemixes && item.isRemix) {
      continue;
    }

    final normArtist = normalizeQueueKey(item.artist);
    final normTitle = normalizeQueueKey(item.title);
    final key = '$normArtist|$normTitle';

    // Rule 1: seed is never repeated (even via another source id with same artist+title)
    if (key == seedDedupKey) {
      continue;
    }

    final existing = dedupedMap[key];
    if (existing == null || item.score > existing.candidate.score) {
      dedupedMap[key] = (candidate: item, originalIndex: i);
    }
  }

  if (dedupedMap.isEmpty) {
    return queue;
  }

  // Rule 5: sort remaining by score descending, stable (original order for ties)
  final sortedEntries = dedupedMap.values.toList()
    ..sort((a, b) {
      final scoreCmp = b.candidate.score.compareTo(a.candidate.score);
      if (scoreCmp != 0) {
        return scoreCmp;
      }
      return a.originalIndex.compareTo(b.originalIndex);
    });

  final pool = <({QueueCandidate candidate, String normArtist})>[
    for (final entry in sortedEntries)
      (
        candidate: entry.candidate,
        normArtist: normalizeQueueKey(entry.candidate.artist),
      ),
  ];

  // Track artist counts and last seen index in queue (seed is at index 0)
  final artistCounts = <String, int>{};
  final lastArtistIndex = <String, int>{};

  if (seedNormArtist.isNotEmpty) {
    artistCounts[seedNormArtist] = 1;
    lastArtistIndex[seedNormArtist] = 0;
  }

  // Linked-list style index array over pool for O(1) removal without shifting 2000 elements
  final n = pool.length;
  final nextIdx = Int32List(n + 1);
  final prevIdx = Int32List(n + 1);
  // Node n acts as sentinel head/tail
  for (var i = 0; i < n; i++) {
    nextIdx[i] = i + 1;
    prevIdx[i] = i == 0 ? n : i - 1;
  }
  nextIdx[n] = 0;
  prevIdx[n] = n - 1;

  void unlink(int node) {
    final p = prevIdx[node];
    final nx = nextIdx[node];
    nextIdx[p] = nx;
    prevIdx[nx] = p;
  }

  // Rule 6, 7, 8: Greedy fill up to maxLength
  while (queue.length < maxLength && nextIdx[n] != n) {
    final targetPos = queue.length;
    var chosenNode = -1;
    var fallbackNode = -1;

    var curr = nextIdx[n];
    while (curr != n) {
      final artist = pool[curr].normArtist;
      final isEmptyArtist = artist.isEmpty;

      // Check maxPerArtist (never relaxed)
      final count = isEmptyArtist ? 0 : (artistCounts[artist] ?? 0);
      if (isEmptyArtist || count < maxPerArtist) {
        // Check minArtistGap: same normalized artist may not appear within
        // minArtistGap positions of the previous one (e.g. if last at 0 and gap=2,
        // indices 1 and 2 are blocked, index 3 is allowed: targetPos - lastPos > minArtistGap)
        final lastPos = isEmptyArtist ? null : lastArtistIndex[artist];
        final passesGap =
            lastPos == null || (targetPos - lastPos) > minArtistGap;

        if (passesGap) {
          chosenNode = curr;
          break;
        } else if (fallbackNode == -1) {
          fallbackNode = curr;
        }
      }
      curr = nextIdx[curr];
    }

    // Rule 7: relax only the gap rule for this one slot if no candidate fits gap rule
    final selected = chosenNode != -1 ? chosenNode : fallbackNode;
    if (selected == -1) {
      // Only candidates exceeding maxPerArtist remain
      break;
    }

    final picked = pool[selected];
    queue.add(picked.candidate);
    unlink(selected);

    if (picked.normArtist.isNotEmpty) {
      artistCounts[picked.normArtist] =
          (artistCounts[picked.normArtist] ?? 0) + 1;
      lastArtistIndex[picked.normArtist] = targetPos;
    }
  }

  return queue;
}
