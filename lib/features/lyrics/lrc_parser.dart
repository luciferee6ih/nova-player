// Standalone LRC parser (line + enhanced word timing, tags, offset) with a
// binary search for the current line. Not wired into the lyrics view yet;
// the player keeps using features/playback/data/lrc_parser.dart.

class LyricWord {
  const LyricWord({required this.start, required this.text});

  final Duration start;
  final String text;
}

class LyricLine {
  const LyricLine({
    required this.time,
    required this.text,
    this.words = const [],
  });

  final Duration time;
  final String text;
  final List<LyricWord> words;
}

class LrcDocument {
  const LrcDocument({
    required this.lines,
    required this.tags,
    required this.offset,
  });

  final List<LyricLine> lines;
  final Map<String, String> tags;
  final Duration offset;
}

final RegExp _lineTimestampRegex = RegExp(
  r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]',
);

final RegExp _wordTimestampRegex = RegExp(
  r'<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>',
);

final RegExp _tagRegex = RegExp(r'^\[([a-zA-Z]+)\s*:\s*(.*?)\]$');

Duration? _parseTimeParts(String minStr, String secStr, String? fracStr) {
  final minutes = int.tryParse(minStr);
  final seconds = int.tryParse(secStr);
  if (minutes == null || seconds == null || seconds > 59) {
    return null;
  }

  var milliseconds = 0;
  if (fracStr != null && fracStr.isNotEmpty) {
    final parsedFrac = int.tryParse(fracStr);
    if (parsedFrac == null) {
      return null;
    }
    if (fracStr.length == 1) {
      milliseconds = parsedFrac * 100;
    } else if (fracStr.length == 2) {
      milliseconds = parsedFrac * 10;
    } else {
      milliseconds = parsedFrac;
    }
  }

  return Duration(
    minutes: minutes,
    seconds: seconds,
    milliseconds: milliseconds,
  );
}

/// LRC `[offset:]` is in milliseconds and a positive value makes the lyrics
/// appear sooner (the standard meaning), so it is subtracted from every
/// timestamp. Times never go below zero.
Duration _applyOffset(Duration base, Duration offset) {
  final shifted = base - offset;
  return shifted.isNegative ? Duration.zero : shifted;
}

List<LyricWord> _parseEnhancedWords(String rawText) {
  final matches = _wordTimestampRegex.allMatches(rawText).toList();
  if (matches.isEmpty) {
    return const [];
  }

  final words = <LyricWord>[];
  for (var i = 0; i < matches.length; i++) {
    final current = matches[i];
    final start = _parseTimeParts(
      current.group(1)!,
      current.group(2)!,
      current.group(3),
    );
    if (start == null) {
      continue;
    }

    final textStart = current.end;
    final textEnd = (i + 1 < matches.length)
        ? matches[i + 1].start
        : rawText.length;
    final segment = rawText.substring(textStart, textEnd);
    words.add(LyricWord(start: start, text: segment));
  }

  return words;
}

String _stripWordTimestamps(String rawText) {
  return rawText.replaceAll(_wordTimestampRegex, '');
}

LrcDocument parseLrc(String input) {
  if (input.isEmpty) {
    return const LrcDocument(lines: [], tags: {}, offset: Duration.zero);
  }

  var sanitized = input;
  if (sanitized.startsWith('\uFEFF')) {
    sanitized = sanitized.substring(1);
  }

  final rawLines = sanitized.split(RegExp(r'\r\n|\r|\n'));
  final tags = <String, String>{};
  var offset = Duration.zero;
  final rawEntries = <({Duration time, String text, List<LyricWord> words})>[];

  for (final rawLine in rawLines) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      continue;
    }

    final timestampMatches = _lineTimestampRegex.allMatches(line).toList();
    if (timestampMatches.isEmpty) {
      final tagMatch = _tagRegex.matchAsPrefix(line);
      if (tagMatch != null) {
        final key = tagMatch.group(1)!.toLowerCase();
        final value = tagMatch.group(2)!.trim();
        tags[key] = value;
        if (key == 'offset') {
          final ms = int.tryParse(value);
          if (ms != null) {
            offset = Duration(milliseconds: ms);
          }
        }
      }
      continue;
    }

    // Ensure timestamps form a contiguous prefix (or valid line timestamps)
    // and extract the lyric payload after the last timestamp bracket.
    var cursor = 0;
    final validTimestamps = <Duration>[];
    var malformedPrefix = false;

    for (final match in timestampMatches) {
      final gap = line.substring(cursor, match.start).trim();
      if (gap.isNotEmpty) {
        if (cursor == 0) {
          malformedPrefix = true;
        }
        break;
      }
      final parsed = _parseTimeParts(
        match.group(1)!,
        match.group(2)!,
        match.group(3),
      );
      if (parsed == null) {
        malformedPrefix = true;
        break;
      }
      validTimestamps.add(parsed);
      cursor = match.end;
    }

    if (malformedPrefix || validTimestamps.isEmpty) {
      continue;
    }

    final payload = line.substring(cursor);
    final rawWords = _parseEnhancedWords(payload);
    final cleanText = _stripWordTimestamps(payload).trim();

    for (final ts in validTimestamps) {
      rawEntries.add((time: ts, text: cleanText, words: rawWords));
    }
  }

  final shiftedLines = <LyricLine>[];
  for (final entry in rawEntries) {
    final shiftedWords = entry.words
        .map(
          (w) => LyricWord(start: _applyOffset(w.start, offset), text: w.text),
        )
        .toList(growable: false);

    shiftedLines.add(
      LyricLine(
        time: _applyOffset(entry.time, offset),
        text: entry.text,
        words: shiftedWords,
      ),
    );
  }

  shiftedLines.sort((a, b) => a.time.compareTo(b.time));

  return LrcDocument(
    lines: List<LyricLine>.unmodifiable(shiftedLines),
    tags: Map<String, String>.unmodifiable(tags),
    offset: offset,
  );
}

int indexAt(List<LyricLine> lines, Duration position) {
  if (lines.isEmpty || position < lines.first.time) {
    return -1;
  }

  var low = 0;
  var high = lines.length - 1;
  var result = -1;

  while (low <= high) {
    final mid = low + ((high - low) >> 1);
    final midTime = lines[mid].time;
    if (midTime <= position) {
      result = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }

  return result;
}
