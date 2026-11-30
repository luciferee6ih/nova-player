import 'dart:math' as math;

import 'radio_queue_builder.dart';

class TrendSighting {
  const TrendSighting({
    required this.title,
    required this.artist,
    required this.source,
    required this.mentions,
    required this.firstSeen,
  });

  final String title;
  final String artist;
  final String source; // e.g. telegram:channelname or worker
  final int mentions;
  final DateTime firstSeen;
}

class MergedTrend {
  const MergedTrend({
    required this.title,
    required this.artist,
    required this.totalMentions,
    required this.sources,
    required this.firstSeen,
    required this.heat,
  });

  final String title;
  final String artist;
  final int totalMentions;
  final Set<String> sources;
  final DateTime firstSeen;
  final double heat;
}

class _TrendAccumulator {
  _TrendAccumulator({
    required this.displayTitle,
    required this.displayArtist,
    required this.bestMentions,
    required this.bestFirstSeen,
    required this.totalMentions,
    required this.earliestFirstSeen,
    required String initialSource,
  }) : sources = {initialSource};

  String displayTitle;
  String displayArtist;
  int bestMentions;
  DateTime bestFirstSeen;
  int totalMentions;
  DateTime earliestFirstSeen;
  final Set<String> sources;

  void add(TrendSighting item) {
    totalMentions += item.mentions;
    sources.add(item.source);

    if (item.firstSeen.isBefore(earliestFirstSeen)) {
      earliestFirstSeen = item.firstSeen;
    }

    final isBetterDisplay = item.mentions > bestMentions ||
        (item.mentions == bestMentions &&
            item.firstSeen.isBefore(bestFirstSeen));
    if (isBetterDisplay) {
      displayTitle = item.title;
      displayArtist = item.artist;
      bestMentions = item.mentions;
      bestFirstSeen = item.firstSeen;
    }
  }
}

List<MergedTrend> mergeTrending(
  List<TrendSighting> items, {
  required DateTime now,
  int limit = 50,
}) {
  if (items.isEmpty || limit <= 0) {
    return const [];
  }

  final groups = <String, _TrendAccumulator>{};

  for (final item in items) {
    final normTitle = normalizeQueueKey(item.title);
    // Rule 6: ignore items with empty normalized title
    if (normTitle.isEmpty) {
      continue;
    }

    final normArtist = normalizeQueueKey(item.artist);
    final key = '$normArtist|$normTitle';

    final existing = groups[key];
    if (existing == null) {
      groups[key] = _TrendAccumulator(
        displayTitle: item.title,
        displayArtist: item.artist,
        bestMentions: item.mentions,
        bestFirstSeen: item.firstSeen,
        totalMentions: item.mentions,
        earliestFirstSeen: item.firstSeen,
        initialSource: item.source,
      );
    } else {
      existing.add(item);
    }
  }

  if (groups.isEmpty) {
    return const [];
  }

  final merged = <MergedTrend>[];
  for (final acc in groups.values) {
    final diffMicros = now.difference(acc.earliestFirstSeen).inMicroseconds;
    final ageHours = diffMicros <= 0
        ? 0.0
        : diffMicros / Duration.microsecondsPerHour;

    final numerator =
        acc.totalMentions * (1.0 + 0.5 * (acc.sources.length - 1));
    final denominator = math.pow(ageHours + 2.0, 1.5).toDouble();
    final heat = numerator / denominator;

    merged.add(
      MergedTrend(
        title: acc.displayTitle,
        artist: acc.displayArtist,
        totalMentions: acc.totalMentions,
        sources: Set<String>.unmodifiable(acc.sources),
        firstSeen: acc.earliestFirstSeen,
        heat: heat,
      ),
    );
  }

  // Rule 5: sort by heat descending, then totalMentions descending, then title ascending
  merged.sort((a, b) {
    final heatCmp = b.heat.compareTo(a.heat);
    if (heatCmp != 0) {
      return heatCmp;
    }
    final mentionsCmp = b.totalMentions.compareTo(a.totalMentions);
    if (mentionsCmp != 0) {
      return mentionsCmp;
    }
    return a.title.compareTo(b.title);
  });

  if (merged.length <= limit) {
    return merged;
  }
  return merged.sublist(0, limit);
}
