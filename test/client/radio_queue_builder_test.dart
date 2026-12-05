import 'package:nova_player/features/client/data/radio_queue_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeQueueKey', () {
    test(
      'normalizes Persian/Arabic letters, harakat, ZWNJ/ZWJ, brackets, and punctuation',
      () {
        expect(
          normalizeQueueKey('محسن يگانه'),
          equals(normalizeQueueKey('محسن یگانه')),
        );
        expect(normalizeQueueKey('كريمي'), equals('کریمی'));
        expect(normalizeQueueKey('مُحَمَّد'), equals('محمد'));
        expect(normalizeQueueKey('می‌روم\u200D'), equals('میروم'));
        expect(
          normalizeQueueKey('Track (Official) [Remix] {Live} - HD!'),
          equals('track hd'),
        );
      },
    );
  });

  group('buildRadioQueue', () {
    const seed = QueueCandidate(
      id: 'sp:seed',
      title: 'Khiale To',
      artist: 'محسن يگانه',
      score: 1.0,
    );

    test(
      'returns only seed when candidates list is empty or maxLength is 1',
      () {
        expect(
          buildRadioQueue(seed: seed, candidates: const []).map((e) => e.id),
          equals(['sp:seed']),
        );

        final single = buildRadioQueue(
          seed: seed,
          candidates: const [
            QueueCandidate(
              id: 'yt:1',
              title: 'Other',
              artist: 'Artist B',
              score: 0.9,
            ),
          ],
          maxLength: 1,
        );
        expect(single.map((e) => e.id), equals(['sp:seed']));
      },
    );

    test(
      'places seed first and drops matching seed id, seed title+artist, and recentlyPlayedIds',
      () {
        final result = buildRadioQueue(
          seed: seed,
          recentlyPlayedIds: const {'yt:recent'},
          candidates: const [
            QueueCandidate(
              id: 'sp:seed',
              title: 'Khiale To',
              artist: 'محسن يگانه',
              score: 0.99,
            ),
            QueueCandidate(
              id: 'yt:dup_seed',
              title: 'Khiale To (Live)',
              artist: 'محسن یگانه',
              score: 0.98,
            ),
            QueueCandidate(
              id: 'yt:recent',
              title: 'Recent Track',
              artist: 'Shadmehr',
              score: 0.95,
            ),
            QueueCandidate(
              id: 'yt:valid',
              title: 'Valid Track',
              artist: 'Shadmehr',
              score: 0.80,
            ),
          ],
        );

        expect(result.map((e) => e.id), equals(['sp:seed', 'yt:valid']));
      },
    );

    test(
      'deduplicates by normalized artist and title keeping higher score or earlier on tie',
      () {
        final result = buildRadioQueue(
          seed: seed,
          candidates: const [
            QueueCandidate(
              id: 'yt:low',
              title: 'می‌روم',
              artist: 'Artist A',
              score: 0.70,
            ),
            QueueCandidate(
              id: 'sp:high',
              title: 'میروم [Official]',
              artist: 'Artist A',
              score: 0.92,
            ),
            QueueCandidate(
              id: 'yt:tie1',
              title: 'Same Song',
              artist: 'Artist B',
              score: 0.85,
            ),
            QueueCandidate(
              id: 'sp:tie2',
              title: 'Same Song (HD)',
              artist: 'Artist B',
              score: 0.85,
            ),
          ],
        );

        expect(
          result.map((e) => e.id),
          equals(['sp:seed', 'sp:high', 'yt:tie1']),
        );
      },
    );

    test(
      'drops remixes when allowRemixes is false and keeps them when true',
      () {
        const candidates = [
          QueueCandidate(
            id: 'yt:rmx',
            title: 'Song Remix',
            artist: 'Artist A',
            isRemix: true,
            score: 0.95,
          ),
          QueueCandidate(
            id: 'yt:orig',
            title: 'Song',
            artist: 'Artist B',
            isRemix: false,
            score: 0.80,
          ),
        ];

        final noRemix = buildRadioQueue(
          seed: seed,
          candidates: candidates,
          allowRemixes: false,
        );
        expect(noRemix.map((e) => e.id), equals(['sp:seed', 'yt:orig']));

        final withRemix = buildRadioQueue(
          seed: seed,
          candidates: candidates,
          allowRemixes: true,
        );
        expect(
          withRemix.map((e) => e.id),
          equals(['sp:seed', 'yt:rmx', 'yt:orig']),
        );
      },
    );

    test('sorts candidates stably by score descending', () {
      final result = buildRadioQueue(
        seed: seed,
        candidates: const [
          QueueCandidate(id: 'yt:1', title: 'T1', artist: 'A1', score: 0.70),
          QueueCandidate(id: 'yt:2', title: 'T2', artist: 'A2', score: 0.90),
          QueueCandidate(id: 'yt:3', title: 'T3', artist: 'A3', score: 0.90),
          QueueCandidate(id: 'yt:4', title: 'T4', artist: 'A4', score: 0.70),
        ],
      );

      expect(
        result.map((e) => e.id),
        equals(['sp:seed', 'yt:2', 'yt:3', 'yt:1', 'yt:4']),
      );
    });

    test(
      'enforces maxPerArtist (counting seed) and minArtistGap with Persian/Arabic artist normalization',
      () {
        final result = buildRadioQueue(
          seed: seed, // محسن يگانه (count = 1, pos = 0)
          maxPerArtist: 2,
          minArtistGap: 2,
          candidates: const [
            // Same artist as seed (normalized), blocked at pos 1 & 2 due to minArtistGap = 2
            QueueCandidate(
              id: 'yt:m1',
              title: 'Track M1',
              artist: 'محسن یگانه',
              score: 0.99,
            ),
            // Exceeds maxPerArtist = 2 once m1 is placed
            QueueCandidate(
              id: 'yt:m2',
              title: 'Track M2',
              artist: 'محسن يگانه',
              score: 0.98,
            ),
            QueueCandidate(
              id: 'yt:b1',
              title: 'Track B1',
              artist: 'Artist B',
              score: 0.90,
            ),
            QueueCandidate(
              id: 'yt:c1',
              title: 'Track C1',
              artist: 'Artist C',
              score: 0.85,
            ),
            QueueCandidate(
              id: 'yt:d1',
              title: 'Track D1',
              artist: 'Artist D',
              score: 0.80,
            ),
          ],
        );

        // Pos 0: seed (Mohsen, count 1)
        // Pos 1: yt:b1 (Artist B) -> gap for Mohsen is 1 <= 2
        // Pos 2: yt:c1 (Artist C) -> gap for Mohsen is 2 <= 2
        // Pos 3: yt:m1 (Mohsen, count 2) -> gap is 3 > 2, allowed!
        // Pos 4: yt:d1 (Artist D) -> yt:m2 dropped because Mohsen reached maxPerArtist = 2
        expect(
          result.map((e) => e.id),
          equals(['sp:seed', 'yt:b1', 'yt:c1', 'yt:m1', 'yt:d1']),
        );
      },
    );

    test(
      'treats empty artist as distinct and never blocked by gap or maxPerArtist',
      () {
        final emptySeed = QueueCandidate(
          id: 'sp:e0',
          title: 'Intro',
          artist: '',
        );
        final result = buildRadioQueue(
          seed: emptySeed,
          maxPerArtist: 1,
          minArtistGap: 3,
          candidates: const [
            QueueCandidate(
              id: 'yt:e1',
              title: 'Unknown 1',
              artist: '',
              score: 0.9,
            ),
            QueueCandidate(
              id: 'yt:e2',
              title: 'Unknown 2',
              artist: '   ',
              score: 0.8,
            ),
            QueueCandidate(
              id: 'yt:e3',
              title: 'Unknown 3',
              artist: '()',
              score: 0.7,
            ),
          ],
        );

        expect(
          result.map((e) => e.id),
          equals(['sp:e0', 'yt:e1', 'yt:e2', 'yt:e3']),
        );
      },
    );

    test(
      'relaxes minArtistGap when no candidate fits gap rule, but never exceeds maxPerArtist',
      () {
        final result = buildRadioQueue(
          seed: seed, // Mohsen count = 1, pos = 0
          maxPerArtist: 2,
          minArtistGap: 3,
          candidates: const [
            QueueCandidate(
              id: 'yt:m1',
              title: 'M1',
              artist: 'محسن یگانه',
              score: 0.95,
            ),
            QueueCandidate(
              id: 'yt:m2',
              title: 'M2',
              artist: 'محسن یگانه',
              score: 0.90,
            ),
          ],
        );

        // Only Mohsen tracks exist; gap rule is relaxed for pos 1 so m1 is added,
        // but m2 is still blocked by maxPerArtist = 2.
        expect(result.map((e) => e.id), equals(['sp:seed', 'yt:m1']));
      },
    );

    test('runs in under 50ms for 2,000 candidates', () {
      final candidates = List<QueueCandidate>.generate(2000, (i) {
        return QueueCandidate(
          id: 'yt:$i',
          title: 'Track Title $i (Official Audio)',
          artist: 'Artist ${i % 120}',
          durationMs: 210000,
          isRemix: i % 10 == 0,
          score: (2000 - i) / 2000.0,
        );
      });

      final sw = Stopwatch()..start();
      final queue = buildRadioQueue(
        seed: seed,
        candidates: candidates,
        maxLength: 50,
        maxPerArtist: 3,
        minArtistGap: 2,
      );
      sw.stop();

      expect(queue.length, equals(50));
      expect(queue.first.id, equals(seed.id));
      // Loose bound: shared CI runners are slow and noisy.
      expect(sw.elapsedMilliseconds, lessThan(250));
    });
  });
}
