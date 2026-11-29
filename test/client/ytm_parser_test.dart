// Parser tests against real anonymous WEB_REMIX captures (copied, minified,
// from BitChord's web/fixtures/innertube; probe track: Radiohead "Let Down").
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/sources/ytm_parser.dart';

Map<String, dynamic> fixture(String name) =>
    jsonDecode(
          File('test/client/fixtures/innertube/$name.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

void main() {
  group('search', () {
    test('songs filter yields playable catalogue tracks with credits', () {
      final r = parseSearch(fixture('search-songs'));
      expect(r.tracks, isNotEmpty);
      final first = r.tracks.first;
      expect(first.ytVideoId, isNotNull);
      expect(first.ytVideoId!.length, 11);
      expect(first.title.toLowerCase(), contains('let down'));
      expect(first.primaryArtist, 'Radiohead');
      expect(first.duration, isNotNull);
      expect(first.artworkUrl, startsWith('https://'));
      expect(first.source, ClientSource.ytm);
      expect(first.isVideo, isFalse);
      // Every row has a title and an id; no videos leak into Songs.
      for (final t in r.tracks) {
        expect(t.title, isNotEmpty);
        expect(t.isVideo, isFalse);
      }
      // Durations are real values, not bucketed.
      expect(
        r.tracks.where((t) => t.duration != null).length,
        greaterThan(r.tracks.length ~/ 2),
      );
    });

    test('albums filter yields album browse items', () {
      final r = parseSearch(fixture('search-albums'));
      expect(r.albums, isNotEmpty);
      final a = r.albums.first;
      expect(a.ytBrowseId, startsWith('MPRE'));
      expect(a.title, isNotEmpty);
      expect(a.artists, isNotEmpty);
    });

    test('"All" tab yields mixed kinds including the top result', () {
      final r = parseSearch(fixture('search-all'));
      expect(r.tracks, isNotEmpty);
      expect(r.albums.isNotEmpty || r.artists.isNotEmpty, isTrue);
      expect(r.tracks.map((t) => t.ytVideoId).toSet().length, r.tracks.length);
      // Rows inside the artist top-result card inherit its credit.
      expect(r.tracks.every((t) => t.artists.isNotEmpty), isTrue);
      expect(r.artists.first.name, 'Radiohead');
    });

    test('suggestions', () {
      final s = parseSearchSuggestions(fixture('search-suggestions'));
      expect(s, isNotEmpty);
      expect(s.first.toLowerCase(), startsWith('radioh'));
      expect(s.toSet().length, s.length);
    });
  });

  group('browse', () {
    test('home shelves', () {
      final shelves = parseShelves(fixture('browse-home'));
      expect(shelves, isNotEmpty);
      for (final s in shelves) {
        expect(s.title, isNotEmpty);
        expect(s.items, isNotEmpty);
      }
    });

    test('moods and genres', () {
      final moods = parseMoodsAndGenres(fixture('browse-moods-and-genres'));
      expect(moods.length, greaterThan(5));
      for (final m in moods) {
        expect(m.title, isNotEmpty);
        expect(m.browseId, isNotEmpty);
      }
      expect(moods.where((m) => m.params != null), isNotEmpty);
    });

    test('album page lists tracks credited to the release artist', () {
      final a = parseAlbumPage(fixture('browse-album'), browseId: 'MPREtest');
      expect(a.title, isNotEmpty);
      expect(a.artists, isNotEmpty);
      expect(a.tracks.length, greaterThan(3));
      for (final t in a.tracks) {
        expect(t.ytVideoId, isNotNull);
        expect(t.artists, isNotEmpty);
        expect(t.album, isNotNull);
        expect(t.artworkUrl, isNotNull);
      }
      expect(a.tracks.where((t) => t.duration != null), isNotEmpty);
    });

    test('playlist page', () {
      final p = parsePlaylistPage(fixture('browse-playlist'), browseId: 'VLx');
      expect(p.title, isNotEmpty);
      expect(p.tracks, isNotEmpty);
      expect(p.tracks.every((t) => t.ytVideoId != null), isTrue);
    });

    test('artist page', () {
      final a = parseArtistPage(fixture('browse-artist'), browseId: 'UCx');
      expect(a.name, isNotEmpty);
      expect(a.topTracks, isNotEmpty);
      expect(a.sections, isNotEmpty);
    });

    test('radio / watch queue', () {
      final q = parseWatchQueue(fixture('next-radio'));
      expect(q.length, greaterThan(5));
      expect(q.map((t) => t.ytVideoId).toSet().length, q.length);
      for (final t in q) {
        expect(t.title, isNotEmpty);
        expect(t.artists, isNotEmpty);
      }
    });
  });

  test('clock durations', () {
    expect(parseClockDuration('4:59'), const Duration(minutes: 4, seconds: 59));
    expect(
      parseClockDuration('1:02:03'),
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
    expect(parseClockDuration('soon'), isNull);
    expect(parseClockDuration(null), isNull);
  });
}
