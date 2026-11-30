import 'dart:math' as math;

class CleanTitle {
  const CleanTitle({
    required this.title,
    required this.artists,
    required this.featured,
    required this.isRemix,
    required this.isLive,
    this.remixBy,
  });

  final String title;
  final List<String> artists;
  final List<String> featured;
  final bool isRemix;
  final bool isLive;
  final String? remixBy;
}

final RegExp _urlRegex = RegExp(
  r'(?:https?:\/\/|www\.|t\.me\/)\S+',
  caseSensitive: false,
);

final RegExp _handleRegex = RegExp(r'(?:^|[\s•|,\-\(\)\[\]])@[a-zA-Z0-9_]{2,}');

final RegExp _telegramPhraseRegex = RegExp(
  // \b only knows ASCII word characters, so the Persian phrases go
  // without it (with it they could never match).
  r'(?:\btelegram\s*(?:channel|bot|id)?\b|کانال\s*تلگرام|ربات\s*تلگرام)',
  caseSensitive: false,
);

final RegExp _emojiRegex = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE00}-\u{FE0F}\u{200D}]',
  unicode: true,
);

final RegExp _bracketRegex = RegExp(r'[\(\[\{【「『]([^\)\]\}\】」』]*)[\)\]\}\】」』]');

final RegExp _noiseKeywordsRegex = RegExp(
  r'\b(?:'
  r'official\s+music\s+video|official\s+video|official\s+audio|'
  r'lyric\s+video|lyrics|visualizer|full\s+hd|hd|4k|8k|mv|audio|'
  r'remastered(?:\s+\d{4})?|remaster(?:\s+\d{4})?|'
  r'hq|mp3|320|128|original\s+mix|radio\s+edit'
  r')\b|'
  r'(?:موزیک\s*ویدیو|آهنگ\s*جدید|با\s*متن|کیفیت\s*بالا|اختصاصی)',
  caseSensitive: false,
);

final RegExp _liveKeywordRegex = RegExp(
  r'\b(?:live(?:\s+performance|\s+version|\s+session)?)\b|(?:اجرای\s*زنده)',
  caseSensitive: false,
);

final RegExp _remixKeywordRegex = RegExp(
  r'\b(?:remix|rmx|mix)\b|(?:ریمیکس)',
  caseSensitive: false,
);

final RegExp _remixByPrefixRegex = RegExp(
  r'(?:remix|rmx|mix|ریمیکس)\s*(?:by|از|:)\s*:?\s*(.+)$',
  caseSensitive: false,
);

final RegExp _remixBySuffixRegex = RegExp(
  r'^(.+?)\s+(?:remix|rmx|mix|ریمیکس)$',
  caseSensitive: false,
);

final RegExp _featInTitleRegex = RegExp(
  r'(?:^|\s)(?:feat\.?|ft\.?|featuring)\s+(.+)$',
  caseSensitive: false,
);

final RegExp _artistSplitRegex = RegExp(
  r'\s*(?:,|\s&\s|\s[xX×]\s|\sand\s|\sو\s|\s•\s|\s\|\s|\bfeat\.?\b|\bft\.?\b|\bfeaturing\b)\s*',
  caseSensitive: false,
);

final RegExp _featMarkerRegex = RegExp(
  r'\b(?:feat\.?|ft\.?|featuring)\b',
  caseSensitive: false,
);

String _stripUrlsHandlesNoise(String input) {
  var s = input;
  s = s.replaceAll(_urlRegex, ' ');
  s = s.replaceAll(_handleRegex, ' ');
  s = s.replaceAll(_telegramPhraseRegex, ' ');
  s = s.replaceAll(_emojiRegex, ' ');
  s = s.replaceAll('•', ' ');
  return s;
}

String _tidyText(String input) {
  var s = input.replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'^[\s\-–—|:;.,/\\]+'), '');
  s = s.replaceAll(RegExp(r'[\s\-–—|:;.,/\\]+$'), '');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isPureNoiseSegment(String segment) {
  final stripped = segment
      .replaceAll(_noiseKeywordsRegex, ' ')
      .replaceAll(RegExp(r'[\s\-–—|:;.,/\\\(\)\[\]]+'), '');
  return stripped.isEmpty;
}

({bool isRemix, String? remixBy, String remainder}) _extractRemixInfo(
  String segment,
) {
  var text = _tidyText(segment);
  if (!_remixKeywordRegex.hasMatch(text)) {
    return (isRemix: false, remixBy: null, remainder: text);
  }

  // Remove non-remix noise words first so "Official Remix Video" cleans cleanly
  text = _tidyText(text.replaceAll(_noiseKeywordsRegex, ' '));

  final byPrefix = _remixByPrefixRegex.firstMatch(text);
  if (byPrefix != null) {
    final remixer = _tidyText(byPrefix.group(1)!);
    final before = _tidyText(text.substring(0, byPrefix.start));
    return (
      isRemix: true,
      remixBy: remixer.isEmpty ? null : remixer,
      remainder: before,
    );
  }

  final bySuffix = _remixBySuffixRegex.firstMatch(text);
  if (bySuffix != null) {
    final remixer = _tidyText(bySuffix.group(1)!);
    // Avoid treating generic descriptors like "Club Remix" or "Extended Remix" as an artist name
    final lower = remixer.toLowerCase();
    const genericPrefixes = {
      'club',
      'extended',
      'radio',
      'deep',
      'bass',
      'slowed',
      'sped up',
      'official',
      'original',
      'new',
      'جدید',
      'اصلی',
    };
    if (remixer.isNotEmpty && !genericPrefixes.contains(lower)) {
      return (isRemix: true, remixBy: remixer, remainder: '');
    }
    return (isRemix: true, remixBy: null, remainder: '');
  }

  final cleaned = _tidyText(text.replaceAll(_remixKeywordRegex, ' '));
  return (isRemix: true, remixBy: null, remainder: cleaned);
}

({List<String> primary, List<String> featured}) _splitArtists(String raw) {
  final cleaned = _tidyText(_stripUrlsHandlesNoise(raw));
  if (cleaned.isEmpty) {
    return (primary: const [], featured: const []);
  }

  final primary = <String>[];
  final featured = <String>[];
  final seen = <String>{};

  void addArtist(String name, {required bool isFeat}) {
    final tidy = _tidyText(name);
    if (tidy.isEmpty) return;
    final key = normalizeKey(tidy);
    if (key.isEmpty || seen.contains(key)) return;
    seen.add(key);
    if (isFeat) {
      featured.add(tidy);
    } else {
      primary.add(tidy);
    }
  }

  // Check if there is an explicit feat./ft./featuring boundary first
  final featMatch = _featMarkerRegex.firstMatch(cleaned);
  if (featMatch != null) {
    final beforeFeat = cleaned.substring(0, featMatch.start);
    final afterFeat = cleaned.substring(featMatch.end);

    for (final part in beforeFeat.split(_artistSplitRegex)) {
      addArtist(part, isFeat: false);
    }
    for (final part in afterFeat.split(_artistSplitRegex)) {
      addArtist(part, isFeat: true);
    }
  } else {
    for (final part in cleaned.split(_artistSplitRegex)) {
      addArtist(part, isFeat: false);
    }
  }

  return (
    primary: List<String>.unmodifiable(primary),
    featured: List<String>.unmodifiable(featured),
  );
}

CleanTitle cleanTitle(String rawTitle, {String? rawArtist}) {
  var workingTitle = _stripUrlsHandlesNoise(rawTitle);
  // A missing or blank artist (only spaces, links or handles) counts as
  // empty, so "Artist - Title" in the title is split below.
  var workingArtist = rawArtist != null
      ? _tidyText(_stripUrlsHandlesNoise(rawArtist))
      : '';

  var isRemix = false;
  var isLive = false;
  String? remixBy;
  final extraFeatured = <String>[];

  // 1. Inspect bracketed segments: (...), [...], {...}
  workingTitle = workingTitle.replaceAllMapped(_bracketRegex, (match) {
    final inner = _tidyText(match.group(1) ?? '');
    if (inner.isEmpty) return ' ';

    if (_liveKeywordRegex.hasMatch(inner)) {
      isLive = true;
      final rest = _tidyText(
        inner
            .replaceAll(_liveKeywordRegex, ' ')
            .replaceAll(_noiseKeywordsRegex, ' '),
      );
      return rest.isEmpty ? ' ' : ' $rest ';
    }

    if (_remixKeywordRegex.hasMatch(inner)) {
      final info = _extractRemixInfo(inner);
      isRemix = isRemix || info.isRemix;
      if (info.remixBy != null && remixBy == null) {
        remixBy = info.remixBy;
      }
      return info.remainder.isEmpty ? ' ' : ' ${info.remainder} ';
    }

    final featMatch = _featInTitleRegex.firstMatch(inner);
    if (featMatch != null) {
      final split = _splitArtists(featMatch.group(1)!);
      extraFeatured.addAll(split.primary);
      extraFeatured.addAll(split.featured);
      return ' ';
    }

    if (_isPureNoiseSegment(inner)) {
      return ' ';
    }

    final withoutNoise = _tidyText(inner.replaceAll(_noiseKeywordsRegex, ' '));
    return withoutNoise.isEmpty ? ' ' : ' $withoutNoise ';
  });

  // 2. Split on pipe '|' or dash ' - ' segments to strip trailing noise / parse "Artist - Title"
  final pipeParts = workingTitle
      .split(RegExp(r'\s+\|\s+'))
      .map(_tidyText)
      .where((p) => p.isNotEmpty)
      .toList();

  if (pipeParts.isNotEmpty) {
    final keptPipeParts = <String>[];
    for (var i = 0; i < pipeParts.length; i++) {
      final part = pipeParts[i];
      if (i > 0 && _isPureNoiseSegment(part)) {
        continue;
      }
      if (i > 0 &&
          _liveKeywordRegex.hasMatch(part) &&
          _isPureNoiseSegment(part.replaceAll(_liveKeywordRegex, ' '))) {
        isLive = true;
        continue;
      }
      if (i > 0 && _remixKeywordRegex.hasMatch(part)) {
        final info = _extractRemixInfo(part);
        isRemix = isRemix || info.isRemix;
        if (info.remixBy != null && remixBy == null) {
          remixBy = info.remixBy;
        }
        if (info.remainder.isNotEmpty) {
          keptPipeParts.add(info.remainder);
        }
        continue;
      }
      keptPipeParts.add(part);
    }
    workingTitle = keptPipeParts.join(' ');
  }

  // Handle dash-separated parts: "Artist - Title - Official Video"
  final dashParts = workingTitle
      .split(RegExp(r'\s+[\-–—]\s+'))
      .map(_tidyText)
      .where((p) => p.isNotEmpty)
      .toList();

  if (dashParts.length >= 2) {
    // Strip trailing noise/remix/live dash segments from right to left
    while (dashParts.length > 1) {
      final last = dashParts.last;
      if (_isPureNoiseSegment(last)) {
        dashParts.removeLast();
        continue;
      }
      if (_liveKeywordRegex.hasMatch(last) &&
          _isPureNoiseSegment(last.replaceAll(_liveKeywordRegex, ' '))) {
        isLive = true;
        dashParts.removeLast();
        continue;
      }
      if (_remixKeywordRegex.hasMatch(last)) {
        final info = _extractRemixInfo(last);
        isRemix = isRemix || info.isRemix;
        if (info.remixBy != null && remixBy == null) {
          remixBy = info.remixBy;
        }
        dashParts.removeLast();
        if (info.remainder.isNotEmpty) {
          dashParts.add(info.remainder);
        }
        break;
      }
      break;
    }

    if (workingArtist.isEmpty && dashParts.length >= 2) {
      workingArtist = dashParts.first;
      workingTitle = dashParts.sublist(1).join(' - ');
    } else {
      workingTitle = dashParts.join(' - ');
    }
  }

  // 3. Extract inline remix/live/feat from remaining title text
  if (_liveKeywordRegex.hasMatch(workingTitle)) {
    isLive = true;
    workingTitle = _tidyText(workingTitle.replaceAll(_liveKeywordRegex, ' '));
  }

  if (_remixKeywordRegex.hasMatch(workingTitle)) {
    final info = _extractRemixInfo(workingTitle);
    isRemix = isRemix || info.isRemix;
    if (info.remixBy != null && remixBy == null) {
      remixBy = info.remixBy;
    }
    if (info.remainder.isNotEmpty) {
      workingTitle = info.remainder;
    }
  }

  final inlineFeat = _featInTitleRegex.firstMatch(workingTitle);
  if (inlineFeat != null) {
    final split = _splitArtists(inlineFeat.group(1)!);
    extraFeatured.addAll(split.primary);
    extraFeatured.addAll(split.featured);
    workingTitle = _tidyText(workingTitle.substring(0, inlineFeat.start));
  }

  // Also check if rawArtist itself carried trailing noise or remix tags
  if (workingArtist.isNotEmpty) {
    final artistDash = workingArtist.split(RegExp(r'\s+[\-–—]\s+'));
    if (artistDash.length > 1 && _isPureNoiseSegment(artistDash.last)) {
      workingArtist = _tidyText(artistDash.first);
    }
    workingArtist = _tidyText(
      workingArtist.replaceAll(_noiseKeywordsRegex, ' '),
    );
  }

  workingTitle = _tidyText(workingTitle.replaceAll(_noiseKeywordsRegex, ' '));

  final parsedArtists = _splitArtists(workingArtist);
  final primaryArtists = List<String>.of(parsedArtists.primary);
  final featuredArtists = List<String>.of(parsedArtists.featured);
  final primaryKeys = primaryArtists.map(normalizeKey).toSet();
  final featuredKeys = featuredArtists.map(normalizeKey).toSet();

  for (final feat in extraFeatured) {
    final tidy = _tidyText(feat);
    final key = normalizeKey(tidy);
    if (key.isNotEmpty &&
        !primaryKeys.contains(key) &&
        !featuredKeys.contains(key)) {
      featuredKeys.add(key);
      featuredArtists.add(tidy);
    }
  }

  return CleanTitle(
    title: workingTitle,
    artists: List<String>.unmodifiable(primaryArtists),
    featured: List<String>.unmodifiable(featuredArtists),
    isRemix: isRemix,
    isLive: isLive,
    remixBy: remixBy != null ? _tidyText(remixBy!) : null,
  );
}

const Map<String, String> _latinDiacriticMap = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ç': 'c',
  'ć': 'c',
  'ĉ': 'c',
  'ċ': 'c',
  'č': 'c',
  'ď': 'd',
  'đ': 'd',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ĝ': 'g',
  'ğ': 'g',
  'ġ': 'g',
  'ģ': 'g',
  'ĥ': 'h',
  'ħ': 'h',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ĩ': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ı': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ĺ': 'l',
  'ļ': 'l',
  'ľ': 'l',
  'ŀ': 'l',
  'ł': 'l',
  'ñ': 'n',
  'ń': 'n',
  'ņ': 'n',
  'ň': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'ŕ': 'r',
  'ŗ': 'r',
  'ř': 'r',
  'ś': 's',
  'ŝ': 's',
  'ş': 's',
  'š': 's',
  'ș': 's',
  'ţ': 't',
  'ť': 't',
  'ŧ': 't',
  'ț': 't',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ũ': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ŵ': 'w',
  'ý': 'y',
  'ÿ': 'y',
  'ŷ': 'y',
  'ź': 'z',
  'ż': 'z',
  'ž': 'z',
  'ß': 'ss',
  'æ': 'ae',
  'œ': 'oe',
};

// Arabic harakat, tatweel, and combining diacritical marks (U+0300..U+036F)
final RegExp _combiningAndHarakatRegex = RegExp(
  r'[\u0300-\u036F\u064B-\u065F\u0670\u06D6-\u06ED\u0640]',
);

// Zero-width non-joiner and other zero-width formatters
final RegExp _zwnjRegex = RegExp(r'[\u200B-\u200F\uFEFF]');

// Keep ASCII letters/digits, Persian/Arabic letters/digits, and whitespace
final RegExp _punctuationRegex = RegExp(
  r'[^a-z0-9\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\s]',
);

String normalizeKey(String s) {
  if (s.isEmpty) return '';

  var lowered = s.toLowerCase();

  // Map Arabic forms to standard Persian forms
  lowered = lowered
      .replaceAll('\u064A', '\u06CC') // ي -> ی
      .replaceAll('\u0649', '\u06CC') // ى -> ی
      .replaceAll('\u0643', '\u06A9') // ك -> ک
      .replaceAll('\u0629', '\u0647'); // ة -> ه

  // Replace ZWNJ with space so word boundaries stay intact if joined via half-space
  lowered = lowered.replaceAll(_zwnjRegex, ' ');

  // Remove combining marks & Arabic harakat
  lowered = lowered.replaceAll(_combiningAndHarakatRegex, '');

  // Map precomposed Latin accented characters
  final buffer = StringBuffer();
  for (var i = 0; i < lowered.length; i++) {
    final ch = lowered[i];
    buffer.write(_latinDiacriticMap[ch] ?? ch);
  }

  var cleaned = buffer.toString();
  cleaned = cleaned.replaceAll(_punctuationRegex, ' ');
  return cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
}

int _levenshteinDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  var prev = List<int>.generate(b.length + 1, (j) => j);
  var curr = List<int>.filled(b.length + 1, 0);

  for (var i = 1; i <= a.length; i++) {
    curr[0] = i;
    final codeA = a.codeUnitAt(i - 1);
    for (var j = 1; j <= b.length; j++) {
      final cost = codeA == b.codeUnitAt(j - 1) ? 0 : 1;
      final deletion = prev[j] + 1;
      final insertion = curr[j - 1] + 1;
      final substitution = prev[j - 1] + cost;
      curr[j] = math.min(deletion, math.min(insertion, substitution));
    }
    final temp = prev;
    prev = curr;
    curr = temp;
  }

  return prev[b.length];
}

double _levenshteinRatio(String a, String b) {
  if (a.isEmpty && b.isEmpty) return 1.0;
  if (a.isEmpty || b.isEmpty) return 0.0;
  final maxLen = math.max(a.length, b.length);
  final dist = _levenshteinDistance(a, b);
  return (1.0 - (dist / maxLen)).clamp(0.0, 1.0);
}

double _tokenJaccard(String a, String b) {
  final tokensA = a.split(' ').where((t) => t.isNotEmpty).toSet();
  final tokensB = b.split(' ').where((t) => t.isNotEmpty).toSet();
  if (tokensA.isEmpty && tokensB.isEmpty) return 1.0;
  if (tokensA.isEmpty || tokensB.isEmpty) return 0.0;

  final intersection = tokensA.intersection(tokensB).length;
  final union = tokensA.union(tokensB).length;
  return intersection / union;
}

double _artistSimilarity(CleanTitle a, CleanTitle b) {
  final setA = <String>{
    ...a.artists.map(normalizeKey).where((k) => k.isNotEmpty),
    ...a.featured.map(normalizeKey).where((k) => k.isNotEmpty),
  };
  final setB = <String>{
    ...b.artists.map(normalizeKey).where((k) => k.isNotEmpty),
    ...b.featured.map(normalizeKey).where((k) => k.isNotEmpty),
  };

  if (setA.isEmpty || setB.isEmpty) {
    return 0.5; // Neutral when one side has missing artist metadata
  }

  final exactIntersection = setA.intersection(setB).length;
  final unionCount = setA.union(setB).length;
  final jaccard = exactIntersection / unionCount;

  // Also compute best pairwise fuzzy similarity for minor spelling differences
  var bestPairSum = 0.0;
  for (final artistA in setA) {
    var best = 0.0;
    for (final artistB in setB) {
      final sim = math.max(
        _levenshteinRatio(artistA, artistB),
        _tokenJaccard(artistA, artistB),
      );
      if (sim > best) best = sim;
    }
    bestPairSum += best;
  }
  final fuzzyAvg = bestPairSum / setA.length;

  return math.max(jaccard, fuzzyAvg * 0.95).clamp(0.0, 1.0);
}

double matchScore(CleanTitle a, CleanTitle b) {
  final normTitleA = normalizeKey(a.title);
  final normTitleB = normalizeKey(b.title);

  if (normTitleA.isEmpty || normTitleB.isEmpty) {
    return 0.0;
  }

  final titleJaccard = _tokenJaccard(normTitleA, normTitleB);
  final titleLev = _levenshteinRatio(normTitleA, normTitleB);
  final titleSim = (titleJaccard * 0.5) + (titleLev * 0.5);

  final artistSim = _artistSimilarity(a, b);

  var score = (titleSim * 0.65) + (artistSim * 0.35);

  // Remix vs non-remix mismatch penalty
  if (a.isRemix != b.isRemix) {
    score *= 0.45;
  } else if (a.isRemix && b.isRemix) {
    final remixerA = a.remixBy != null ? normalizeKey(a.remixBy!) : '';
    final remixerB = b.remixBy != null ? normalizeKey(b.remixBy!) : '';
    if (remixerA.isNotEmpty && remixerB.isNotEmpty) {
      final remixerSim = math.max(
        _levenshteinRatio(remixerA, remixerB),
        _tokenJaccard(remixerA, remixerB),
      );
      if (remixerSim < 0.5) {
        score *= 0.70;
      }
    }
  }

  // Live vs studio mismatch penalty
  if (a.isLive != b.isLive) {
    score *= 0.75;
  }

  return score.clamp(0.0, 1.0);
}
