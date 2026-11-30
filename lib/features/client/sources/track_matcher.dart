// Matches a Spotify track to the same recording on YouTube Music.
//
// Approach inspired by BitChord's TrackMatcher
// (https://github.com/kushagrasinghx/BitChord, GPL-3.0): the title is split
// into the words that carry identity, the "version" words that mean a
// different take (remix, live, acoustic…) and packaging that is thrown away
// (brackets, feat. credits, "Official Audio"). Versions must agree in both
// directions; packaging never vetoes a match.
//
// Order of evidence:
//   1. ISRC: if both sides carry one and they agree, it is the same
//      recording. YouTube Music search rows carry no ISRC, so in practice the
//      ISRC is used as a search query (YouTube indexes it and usually answers
//      with the exact catalogue track) and the result is still scored.
//   2. Normalised title + primary artist + duration within ±3 s (an exact
//      difference, not bucketed), scored; the best candidate above the
//      threshold wins.
// Results (including "no match") are cached per Spotify track id / ISRC.

import 'dart:math' as math;

import '../data/models/client_models.dart';
import '../data/title_cleaner.dart';
import '../repositories/lru_cache.dart';

/// Breakdown of why a candidate scored what it did (useful in tests/logs).
class MatchScore {
  const MatchScore({
    required this.total,
    required this.title,
    required this.artist,
    required this.duration,
    this.isrcMatch = false,
  });

  final double total;
  final double title;
  final double artist;
  final double duration;
  final bool isrcMatch;

  @override
  String toString() =>
      'MatchScore(${total.toStringAsFixed(3)}: title=${title.toStringAsFixed(2)} '
      'artist=${artist.toStringAsFixed(2)} dur=${duration.toStringAsFixed(2)}'
      '${isrcMatch ? ' isrc' : ''})';
}

/// The parts of a title that matter for matching.
class TitleParts {
  const TitleParts(this.core, this.versions);

  /// Normalised identity words joined by single spaces.
  final String core;

  /// Version markers ("remix", "live", …), normalised to English keys.
  final Set<String> versions;

  /// [core] with all spaces removed (absorbs ZWNJ / spacing differences in
  /// Persian and similar scripts).
  String get compact => core.replaceAll(' ', '');

  @override
  String toString() => 'TitleParts($core, $versions)';
}

abstract final class TrackNormalizer {
  /// Version words → canonical key. Matched as whole words.
  static const Map<String, String> _versionWords = {
    'remix': 'remix',
    'rmx': 'remix',
    'live': 'live',
    'acoustic': 'acoustic',
    'unplugged': 'acoustic',
    'instrumental': 'instrumental',
    'karaoke': 'karaoke',
    'cover': 'cover',
    'slowed': 'slowed',
    'reverb': 'slowed',
    'sped': 'sped',
    'nightcore': 'sped',
    'demo': 'demo',
    'extended': 'extended',
    'version': '',
    // Persian
    'ریمیکس': 'remix',
    'زنده': 'live',
    'لایو': 'live',
    'اجرای': '',
    'آکوستیک': 'acoustic',
    'آکوستیک‌': 'acoustic',
    'بیکلام': 'instrumental',
    'کاور': 'cover',
  };

  /// Packaging words dropped from the identity part.
  static const Set<String> _noise = {
    'official',
    'audio',
    'video',
    'music',
    'lyric',
    'lyrics',
    'visualizer',
    'visualiser',
    'hd',
    'hq',
    '4k',
    'mv',
    'remaster',
    'remastered',
    'explicit',
    'clean',
    // "Radio Edit" / "Original Mix" label the default cut; treating them as
    // versions would reject the plain upload of the same recording.
    'radio',
    'edit',
    'original',
    'mix',
    'موزیک',
    'ویدیو',
    'ویدئو',
    'رسمی',
    'متن',
    'آهنگ',
    'جدید',
  };

  /// Latin letters with diacritics → base letter (no `dart:core` Unicode
  /// normaliser is available).
  static const Map<String, String> _latinFold = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', //
    'ç': 'c', 'č': 'c', 'ć': 'c', //
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ė': 'e', 'ę': 'e', //
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ı': 'i', //
    'ñ': 'n', 'ń': 'n', //
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', //
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', //
    'ý': 'y', 'ÿ': 'y', 'ş': 's', 'š': 's', 'ś': 's', 'ß': 'ss', //
    'ž': 'z', 'ź': 'z', 'ż': 'z', 'ğ': 'g', 'ł': 'l', 'đ': 'd', //
  };

  /// Unifies Arabic-script variants so Persian titles typed with an Arabic
  /// keyboard (or the other way round) compare equal, and drops diacritics,
  /// tatweel and zero-width joiners.
  static String _foldScript(String s) {
    final b = StringBuffer();
    for (final rune in s.runes) {
      switch (rune) {
        case 0x064A || 0x0649 || 0x06D2: // ي ى ے → ی
          b.writeCharCode(0x06CC);
        case 0x0643: // ك → ک
          b.writeCharCode(0x06A9);
        case 0x0629: // ة → ه
          b.writeCharCode(0x0647);
        case 0x0623 || 0x0625 || 0x0671: // أ إ ٱ → ا
          b.writeCharCode(0x0627);
        case 0x0624: // ؤ → و
          b.writeCharCode(0x0648);
        case 0x0640: // tatweel
          break;
        case 0x200C || 0x200D || 0x200E || 0x200F || 0xFEFF: // ZWNJ/ZWJ/marks
          b.write(' ');
        default:
          if ((rune >= 0x064B && rune <= 0x065F) || rune == 0x0670) {
            break; // harakat
          }
          if (rune >= 0x06F0 && rune <= 0x06F9) {
            b.writeCharCode(0x30 + rune - 0x06F0); // Persian digits
          } else if (rune >= 0x0660 && rune <= 0x0669) {
            b.writeCharCode(0x30 + rune - 0x0660); // Arabic-Indic digits
          } else {
            final ch = String.fromCharCode(rune);
            b.write(_latinFold[ch] ?? ch);
          }
      }
    }
    return b.toString();
  }

  static final _brackets = RegExp(r'[\(\[\{【（][^\)\]\}】）]*[\)\]\}】）]');
  static final _feat = RegExp(
    r'\s(?:feat\.?|ft\.?|featuring|prod\.?(?:\s+by)?)\s.*$',
    caseSensitive: false,
  );
  static final _dashSuffix = RegExp(r'\s[-–—|]\s.*$');
  static final _nonWord = RegExp(r'[^\p{L}\p{N}\s]', unicode: true);
  static final _spaces = RegExp(r'\s+');

  static String _clean(String s) =>
      s.replaceAll(_nonWord, ' ').replaceAll(_spaces, ' ').trim();

  /// Lowercased, script-folded text with punctuation removed. Keeps letters
  /// of every script (Persian, Arabic, CJK…), digits and single spaces.
  static String basic(String s) => _clean(_foldScript(s.toLowerCase()));

  /// Splits a raw title into identity words and version markers.
  ///
  /// Strips `(…)`, `[…]`, `feat./ft.` credits and " - suffix" packaging from
  /// the identity part; version words are collected from the whole title,
  /// brackets and suffix included, so "Song (Live)" ≠ "Song".
  static TitleParts parseTitle(String raw) {
    final lower = _foldScript(raw.toLowerCase());
    final versions = <String>{};
    for (final w in _clean(lower).split(' ')) {
      final key = _versionWords[w];
      if (key != null && key.isNotEmpty) versions.add(key);
    }
    // "sped up" / "بی کلام" are two words.
    final cleaned = _clean(lower);
    if (RegExp(r'\bsped up\b').hasMatch(cleaned)) versions.add('sped');
    if (cleaned.contains('بی کلام')) versions.add('instrumental');

    var core = lower.replaceAll(_brackets, ' ');
    core = core.replaceAll(_feat, ' ');
    // A " - Remastered 2011" / " - Live at X" suffix is packaging or version
    // info (already collected above). Keep it when nothing else is left.
    final noSuffix = core.replaceAll(_dashSuffix, ' ');
    if (_clean(noSuffix).isNotEmpty) core = noSuffix;
    final words = _clean(core)
        .split(' ')
        .where(
          (w) =>
              w.isNotEmpty &&
              !_noise.contains(w) &&
              !_versionWords.containsKey(w),
        )
        .toList();
    // Never let normalisation erase the whole title ("Live", "Remix").
    final coreText = words.isEmpty ? _clean(core) : words.join(' ');
    return TitleParts(coreText, versions);
  }

  /// Normalised title (identity part only).
  static String title(String raw) => parseTitle(raw).core;

  /// Normalised artist name ("The" dropped, script folded).
  static String artist(String raw) {
    var a = basic(raw);
    if (a.startsWith('the ')) a = a.substring(4);
    return a;
  }

  /// Every credited name in an artist line ("A, B & C feat. D").
  static List<String> artistNames(String line) => line
      .split(
        RegExp(
          r'\s*(?:,|&|،|\sx\s|\sand\s|\sو\s|feat\.?|ft\.?)\s*',
          caseSensitive: false,
        ),
      )
      .map(artist)
      .where((s) => s.isNotEmpty)
      .toList();
}

/// Scores candidates against a target track.
abstract final class TrackScorer {
  /// Maximum allowed runtime difference.
  static const durationTolerance = Duration(seconds: 3);

  /// Minimum total score for a candidate to count as a match.
  static const threshold = 0.62;

  static Set<String> _tokens(String s) =>
      s.split(' ').where((t) => t.isNotEmpty).toSet();

  static double titleSimilarity(TitleParts a, TitleParts b) {
    if (a.compact.isEmpty || b.compact.isEmpty) return 0;
    if (a.compact == b.compact) return 1;
    final ta = _tokens(a.core);
    final tb = _tokens(b.core);
    final inter = ta.intersection(tb).length;
    final union = ta.union(tb).length;
    final jaccard = union == 0 ? 0.0 : inter / union;
    // One title fully containing the other ("Paniyon Sa" vs
    // "Paniyon Sa Satyamev Jayate" left over after normalisation).
    final contained =
        (ta.isNotEmpty && tb.containsAll(ta)) ||
        (tb.isNotEmpty && ta.containsAll(tb));
    return math.max(jaccard, contained ? 0.8 : 0);
  }

  /// 1 when the primary artist is credited on the candidate, 0.8 when any
  /// artist is shared, 0 when both sides name artists and none agree, and a
  /// neutral 0.5 when either side has no credit.
  static double artistSimilarity(ClientTrack target, ClientTrack cand) {
    final want = [
      for (final a in target.artists) ...TrackNormalizer.artistNames(a.name),
    ];
    final have = [
      for (final a in cand.artists) ...TrackNormalizer.artistNames(a.name),
    ];
    if (want.isEmpty || have.isEmpty) return 0.5;
    bool same(String x, String y) =>
        x == y ||
        x.replaceAll(' ', '') == y.replaceAll(' ', '') ||
        (x.length >= 4 && y.contains(x)) ||
        (y.length >= 4 && x.contains(y));
    if (have.any((h) => same(want.first, h))) return 1;
    if (want.any((w) => have.any((h) => same(w, h)))) return 0.8;
    return 0;
  }

  /// Null when both durations are known and differ by more than ±3 s.
  static double? durationScore(Duration? a, Duration? b) {
    if (a == null || b == null) return 0.5;
    final diffMs = (a - b).inMilliseconds.abs();
    if (diffMs > durationTolerance.inMilliseconds) return null;
    return 1 - 0.5 * diffMs / durationTolerance.inMilliseconds;
  }

  /// Scores [cand] for [target], or null when it is ruled out.
  static MatchScore? score(ClientTrack target, ClientTrack cand) {
    final ti = target.isrc;
    final ci = cand.isrc;
    if (ti != null && ci != null && ti.isNotEmpty) {
      if (ti.toUpperCase() == ci.toUpperCase()) {
        return const MatchScore(
          total: 2,
          title: 1,
          artist: 1,
          duration: 1,
          isrcMatch: true,
        );
      }
    }
    final want = TrackNormalizer.parseTitle(target.title);
    final got = TrackNormalizer.parseTitle(cand.title);
    // A different take is a different recording, both ways round.
    if (want.versions.length != got.versions.length ||
        !want.versions.containsAll(got.versions)) {
      return null;
    }
    final title = titleSimilarity(want, got);
    if (title < 0.5) return null;
    final duration = durationScore(target.duration, cand.duration);
    if (duration == null) return null;
    final artist = artistSimilarity(target, cand);
    // Credit mismatch (e.g. Persian name vs its Latin transliteration) is
    // only tolerated for an exact title with a confirmed runtime.
    if (artist == 0 &&
        !(title == 1 && target.duration != null && cand.duration != null)) {
      return null;
    }
    var total = 0.5 * title + 0.3 * artist + 0.2 * duration;
    if (cand.isVideo) total -= 0.08; // prefer the catalogue (ATV) track
    return MatchScore(
      total: total,
      title: title,
      artist: artist,
      duration: duration,
    );
  }

  /// Candidates that pass, best first.
  static List<(ClientTrack, MatchScore)> rank(
    ClientTrack target,
    Iterable<ClientTrack> candidates,
  ) {
    final scored = <(ClientTrack, MatchScore)>[];
    for (final c in candidates) {
      final s = score(target, c);
      if (s != null && s.total >= threshold) scored.add((c, s));
    }
    // Stable: equal scores keep the search engine's order.
    final indexed = scored.indexed.toList()
      ..sort((a, b) {
        final byScore = b.$2.$2.total.compareTo(a.$2.$2.total);
        return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed) e.$2];
  }

  static ClientTrack? best(ClientTrack target, Iterable<ClientTrack> cands) {
    final r = rank(target, cands);
    return r.isEmpty ? null : r.first.$1;
  }
}

/// Searches YouTube Music for a Spotify track and caches the outcome.
class TrackMatcher {
  TrackMatcher({required this.searchSongs, int cacheSize = 2000})
    : _cache = LruCache(cacheSize);

  /// YouTube Music "Songs" search.
  final Future<List<ClientTrack>> Function(String query) searchSongs;
  final LruCache<String, _CachedMatch> _cache;
  final Map<String, Future<ClientTrack?>> _inFlight = {};

  static String? _cacheKey(ClientTrack t) => t.spotifyTrackId != null
      ? 'sp:${t.spotifyTrackId}'
      : t.isrc != null
      ? 'isrc:${t.isrc}'
      // Rows without ids (trending titles): by cleaned title and artist.
      : t.title.trim().isNotEmpty
      ? 'q:${normalizeKey(t.title)}|${normalizeKey(t.primaryArtist)}'
      : null;

  /// Number of cached outcomes (hits and misses).
  int get cachedCount => _cache.length;

  /// Seeds the cache, e.g. from a persisted table.
  void remember(ClientTrack spotify, String? ytVideoId) {
    final k = _cacheKey(spotify);
    if (k != null) _cache.put(k, _CachedMatch(ytVideoId));
  }

  /// The hybrid track (Spotify metadata + YouTube videoId), or null when no
  /// candidate is convincing.
  Future<ClientTrack?> match(ClientTrack spotify) {
    if (spotify.isPlayable) return Future.value(spotify);
    final key = _cacheKey(spotify);
    if (key != null) {
      final hit = _cache.get(key);
      if (hit != null) {
        return Future.value(
          hit.videoId == null ? null : _hybrid(spotify, hit.videoId!),
        );
      }
      final pending = _inFlight[key];
      if (pending != null) return pending;
    }
    final f = _search(spotify).whenComplete(() {
      if (key != null) _inFlight.remove(key);
    });
    if (key != null) _inFlight[key] = f;
    return f;
  }

  Future<ClientTrack?> _search(ClientTrack spotify) async {
    final key = _cacheKey(spotify);
    final tried = <String>{};
    final seen = <ClientTrack>[];
    for (final q in queriesFor(spotify)) {
      if (!tried.add(q)) continue;
      List<ClientTrack> cands;
      try {
        cands = await searchSongs(q);
      } catch (_) {
        continue; // network hiccup on one query; try the next
      }
      final best = TrackScorer.best(spotify, cands);
      if (best != null) {
        if (key != null) _cache.put(key, _CachedMatch(best.ytVideoId));
        return _hybrid(spotify, best.ytVideoId!, yt: best);
      }
      seen.addAll(cands);
    }
    // Rows with no catalogue id (trending titles from Telegram / YouTube)
    // often carry credits the scorer above cannot read; the title cleaner's
    // fuzzy score gets a second, stricter look at what the search returned.
    if (spotify.spotifyTrackId == null && spotify.isrc == null) {
      final loose = looseBest(spotify, seen);
      if (loose != null) {
        if (key != null) _cache.put(key, _CachedMatch(loose.ytVideoId));
        return _hybrid(spotify, loose.ytVideoId!, yt: loose);
      }
    }
    if (key != null) _cache.put(key, const _CachedMatch(null));
    return null;
  }

  /// Score a looser match must reach (title cleaner's [matchScore]).
  static const double looseThreshold = 0.82;

  /// The best playable candidate by the title cleaner's score, when it is
  /// at least [looseThreshold] and both sides agree on remix / live.
  static ClientTrack? looseBest(ClientTrack target, List<ClientTrack> cands) {
    final want = cleanTitle(target.title, rawArtist: target.artistLine);
    ClientTrack? best;
    var bestScore = looseThreshold;
    for (final c in cands) {
      if (!c.isPlayable) continue;
      final got = cleanTitle(c.title, rawArtist: c.artistLine);
      if (got.isRemix != want.isRemix || got.isLive != want.isLive) continue;
      final s = matchScore(want, got);
      if (s >= bestScore) {
        best = c;
        bestScore = s;
      }
    }
    return best;
  }

  /// Search queries, most specific first: ISRC, "title artist", title.
  static List<String> queriesFor(ClientTrack t) {
    final title = TrackNormalizer.parseTitle(t.title);
    final versions = title.versions.join(' ');
    final display = [
      t.title
          .replaceAll(TrackNormalizer._brackets, ' ')
          .replaceAll(TrackNormalizer._feat, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      versions,
    ].where((s) => s.isNotEmpty).join(' ');
    final q = <String>[
      if (t.isrc != null && t.isrc!.isNotEmpty) t.isrc!,
      if (t.primaryArtist.isNotEmpty) '$display ${t.primaryArtist}',
      display,
    ];
    return q.toSet().toList();
  }

  static ClientTrack _hybrid(
    ClientTrack spotify,
    String videoId, {
    ClientTrack? yt,
  }) => spotify.copyWith(
    ytVideoId: videoId,
    artworkUrl: spotify.artworkUrl ?? yt?.artworkUrl,
    duration: spotify.duration ?? yt?.duration,
    source: ClientSource.hybrid,
  );
}

class _CachedMatch {
  const _CachedMatch(this.videoId);
  final String? videoId;
}
