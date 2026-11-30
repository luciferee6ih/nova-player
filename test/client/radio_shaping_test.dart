import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/data/radio_shaping.dart';

ClientTrack yt(String id, String title, String artist) => ClientTrack(
  title: title,
  artists: [ClientArtistRef(artist)],
  ytVideoId: id,
  source: ClientSource.ytm,
);

void main() {
  test('seed leads, duplicates across uploads are dropped', () {
    final seed = yt('s', 'Seed', 'A');
    final q = shapeRadioQueue(seed, [
      yt('1', 'Song One', 'B'),
      yt('2', 'Song One (Official Video)', 'B'),
      yt('3', 'Seed', 'A'),
      yt('4', 'Other', 'C'),
    ]);
    expect(q.map((t) => t.ytVideoId), ['s', '1', '4']);
  });

  test('the same artist is spread out and capped', () {
    final seed = yt('s', 'Seed', 'A');
    final q = shapeRadioQueue(seed, [
      for (var i = 0; i < 6; i++) yt('a$i', 'A song $i', 'A'),
      yt('b', 'B song', 'B'),
      yt('c', 'C song', 'C'),
      yt('d', 'D song', 'D'),
    ]);
    expect(q.first.ytVideoId, 's');
    expect(q.where((t) => t.primaryArtist == 'A').length, lessThanOrEqualTo(4));
    // Other artists come first; A returns only after the gap.
    expect(q.map((t) => t.primaryArtist).take(4), ['A', 'B', 'C', 'A']);
    expect(q.map((t) => t.ytVideoId), containsAll(['b', 'c', 'd']));
  });

  test('keeps YouTube Music order when nothing needs moving', () {
    final seed = yt('s', 'Seed', 'A');
    final radio = [
      yt('1', 'One', 'B'),
      yt('2', 'Two', 'C'),
      yt('3', 'Three', 'D'),
    ];
    expect(shapeRadioQueue(seed, radio).map((t) => t.ytVideoId), [
      's',
      '1',
      '2',
      '3',
    ]);
  });
}
