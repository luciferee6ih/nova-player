// Weekly stars ("Top of the week"): wire models for the NOVA Worker.
//
// Contract (all routes send X-Nova-Key; star routes also X-Nova-Device):
//   POST   /v1/star          {trackId,title,artist?,artwork?,source?}
//   DELETE /v1/star          {trackId}  (also ?trackId=)
//   GET    /v1/star/status?trackIds=a,b      (<= 100 ids)
//   GET    /v1/top-week?limit=1..100&week=current|previous

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// What the Worker accepts as a track id.
final RegExp kStarTrackIdPattern = RegExp(r'^[A-Za-z0-9._:\-]{1,128}$');

/// Max ids per status request.
const int kStarStatusBatch = 100;

/// A track as sent to POST /v1/star.
@immutable
class StarTrack {
  const StarTrack({
    required this.trackId,
    required this.title,
    this.artist = '',
    this.artwork,
    this.source,
  });

  final String trackId;
  final String title;
  final String artist;

  /// Only https URLs are accepted by the Worker; anything else is dropped.
  final String? artwork;
  final String? source;

  Map<String, dynamic> toJson() => {
    'trackId': trackId,
    'title': _clip(title),
    if (artist.trim().isNotEmpty) 'artist': _clip(artist),
    if (artwork != null &&
        artwork!.startsWith('https://') &&
        artwork!.length <= 500)
      'artwork': artwork,
    if (source != null) 'source': source,
  };

  static String _clip(String s) {
    final t = s.trim();
    final runes = t.runes;
    return runes.length <= 200 ? t : String.fromCharCodes(runes.take(200));
  }

  /// A YouTube Music / YouTube track: `yt:<videoId>`.
  static StarTrack youtube({
    required String videoId,
    required String title,
    String artist = '',
    String? artwork,
  }) => StarTrack(
    trackId: 'yt:$videoId',
    title: title,
    artist: artist,
    artwork: artwork,
    source: 'ytm',
  );

  /// A local file. Files have no global id, so the id is derived from the
  /// normalized artist and title: the same song starred from two phones
  /// counts as one entry. `lc:` + 32 hex chars of SHA-1.
  static StarTrack local({required String title, String? artist}) => StarTrack(
    trackId: localTrackId(title: title, artist: artist),
    title: title,
    artist: artist ?? '',
    source: 'local',
  );
}

/// Lowercases, unifies Arabic/Persian letter forms and digits, drops
/// bracketed suffixes ("(Official Video)", "[Remastered]") and collapses
/// punctuation/whitespace, so tags written slightly differently still match.
String normalizeForStarId(String s) {
  var t = s.toLowerCase();
  const map = {
    'ي': 'ی', 'ى': 'ی', 'ك': 'ک', 'ة': 'ه', 'ۀ': 'ه', 'أ': 'ا', 'إ': 'ا',
    'آ': 'ا', '\u200c': ' ', // ZWNJ
  };
  map.forEach((k, v) => t = t.replaceAll(k, v));
  // Persian and Arabic-Indic digits to ASCII.
  t = t.replaceAllMapped(
    RegExp('[۰-۹]'),
    (m) => '${m[0]!.codeUnitAt(0) - 0x06F0}',
  );
  t = t.replaceAllMapped(
    RegExp('[٠-٩]'),
    (m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
  );
  t = t.replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' ');
  // Keep letters (any script) and digits; everything else separates words.
  t = t.replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ');
  return t.trim();
}

String localTrackId({required String title, String? artist}) {
  final key =
      '${normalizeForStarId(artist ?? '')}\n${normalizeForStarId(title)}';
  return 'lc:${sha1.convert(utf8.encode(key)).toString().substring(0, 32)}';
}

/// Response of POST / DELETE /v1/star.
@immutable
class StarResult {
  const StarResult({
    required this.trackId,
    required this.starred,
    this.stars,
    this.already = false,
    this.removed = false,
  });

  final String trackId;
  final bool starred;
  final int? stars;
  final bool already;
  final bool removed;

  factory StarResult.fromJson(
    Map<String, dynamic> j, {
    required bool fallback,
  }) => StarResult(
    trackId: '${j['trackId'] ?? ''}',
    starred: j['starred'] is bool ? j['starred'] as bool : fallback,
    stars: (j['stars'] as num?)?.toInt(),
    already: j['already'] == true,
    removed: j['removed'] == true,
  );
}

/// Response of GET /v1/star/status.
@immutable
class StarStatus {
  const StarStatus({required this.starred, this.used, this.limit});

  /// trackId -> starred by this device this week.
  final Map<String, bool> starred;
  final int? used;
  final int? limit;

  /// Accepts the final `{"a":true}` map and the earlier draft's `["a"]` list.
  factory StarStatus.fromJson(Map<String, dynamic> j, List<String> asked) {
    final raw = j['starred'];
    final out = <String, bool>{for (final id in asked) id: false};
    if (raw is Map) {
      raw.forEach((k, v) => out['$k'] = v == true);
    } else if (raw is List) {
      for (final id in raw) {
        out['$id'] = true;
      }
    }
    return StarStatus(
      starred: out,
      used: (j['used'] as num?)?.toInt(),
      limit: (j['limit'] as num?)?.toInt(),
    );
  }
}

@immutable
class TopWeekItem {
  const TopWeekItem({
    required this.rank,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.stars,
    this.artwork,
    this.source,
  });

  final int rank;
  final String trackId;
  final String title;
  final String artist;
  final int stars;
  final String? artwork;
  final String? source;

  StarTrack toStarTrack() => StarTrack(
    trackId: trackId,
    title: title,
    artist: artist,
    artwork: artwork,
    source: source,
  );

  static TopWeekItem? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['trackId'];
    final title = raw['title'];
    if (id is! String || title is! String) return null;
    final art = raw['artwork'];
    return TopWeekItem(
      rank: (raw['rank'] as num?)?.toInt() ?? 0,
      trackId: id,
      title: title,
      artist: raw['artist'] is String ? raw['artist'] as String : '',
      stars: (raw['stars'] as num?)?.toInt() ?? 0,
      artwork: art is String && art.startsWith('https://') ? art : null,
      source: raw['source'] is String ? raw['source'] as String : null,
    );
  }
}

@immutable
class TopWeek {
  const TopWeek({
    required this.week,
    required this.weekStart,
    required this.weekEnd,
    required this.items,
    this.generatedAt,
  });

  /// Saturday (Tehran) the week starts on, "YYYY-MM-DD".
  final String week;

  /// UTC instants; [weekEnd] is exclusive.
  final DateTime weekStart;
  final DateTime weekEnd;
  final DateTime? generatedAt;
  final List<TopWeekItem> items;

  /// Parses the /v1/top-week body. Unknown schema versions are still read
  /// field by field; malformed items are skipped rather than failing all.
  factory TopWeek.fromJson(Map<String, dynamic> j, {DateTime? now}) {
    final start = DateTime.tryParse('${j['weekStart']}')?.toUtc();
    final end = DateTime.tryParse('${j['weekEnd']}')?.toUtc();
    final items = <TopWeekItem>[];
    final raw = j['items'];
    if (raw is List) {
      for (final r in raw) {
        final item = TopWeekItem.tryParse(r);
        if (item != null) items.add(item);
      }
    }
    items.sort((a, b) => a.rank.compareTo(b.rank));
    final fallbackStart = start ?? tehranWeekStart(now ?? DateTime.now());
    return TopWeek(
      week: j['week'] is String ? j['week'] as String : '',
      weekStart: fallbackStart,
      weekEnd: end ?? fallbackStart.add(const Duration(days: 7)),
      generatedAt: DateTime.tryParse('${j['generatedAt']}')?.toUtc(),
      items: List.unmodifiable(items),
    );
  }
}

/// Asia/Tehran is a fixed UTC+03:30 (no DST since 2022).
const Duration kTehranOffset = Duration(hours: 3, minutes: 30);

/// The UTC instant of the Saturday 00:00 Tehran that starts the voting week
/// containing [now]. Mirrors the Worker's weekOf().
DateTime tehranWeekStart(DateTime now) {
  final local = now.toUtc().add(kTehranOffset);
  final day = DateTime.utc(local.year, local.month, local.day);
  final sinceSaturday = (day.weekday - DateTime.saturday) % 7;
  return day.subtract(Duration(days: sinceSaturday)).subtract(kTehranOffset);
}
