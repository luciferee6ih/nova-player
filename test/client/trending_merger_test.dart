import 'dart:math' as math;

import 'package:nova_player/features/client/data/trending_merger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 12, 0, 0);

  group('mergeTrending', () {
    test('returns empty list when input is empty or limit <= 0', () {
      expect(mergeTrending(const [], now: now), isEmpty);
      expect(
        mergeTrending(
          [
            TrendSighting(
              title: 'Song',
              artist: 'Artist',
              source: 'worker',
              mentions: 5,
              firstSeen: now,
            ),
          ],
          now: now,
          limit: 0,
        ),
        isEmpty,
      );
    });

    test('ignores items with empty normalized title', () {
      final result = mergeTrending(
        [
          TrendSighting(
            title: '   (Official Video) [] {} !!!  ',
            artist: 'Some Artist',
            source: 'worker',
            mentions: 100,
            firstSeen: now,
          ),
          TrendSighting(
            title: 'Valid Song',
            artist: 'Some Artist',
            source: 'worker',
            mentions: 1,
            firstSeen: now,
          ),
        ],
        now: now,
      );

      expect(result, hasLength(1));
      expect(result.single.title, equals('Valid Song'));
    });

    test('groups Persian/Arabic variants and ZWNJ differences together', () {
      final t1 = now.subtract(const Duration(hours: 2));
      final t2 = now.subtract(const Duration(hours: 1));

      final result = mergeTrending(
        [
          TrendSighting(
            title: 'می‌روم',
            artist: 'محسن يگانه',
            source: 'telegram:chan1',
            mentions: 4,
            firstSeen: t1,
          ),
          TrendSighting(
            title: 'میروم (Official)',
            artist: 'محسن یگانه',
            source: 'telegram:chan2',
            mentions: 9,
            firstSeen: t2,
          ),
        ],
        now: now,
      );

      expect(result, hasLength(1));
      final trend = result.single;
      expect(trend.totalMentions, equals(13));
      expect(trend.sources, equals({'telegram:chan1', 'telegram:chan2'}));
      expect(trend.firstSeen, equals(t1));
      // Highest mentions (9) wins display title and artist
      expect(trend.title, equals('میروم (Official)'));
      expect(trend.artist, equals('محسن یگانه'));
    });

    test('breaks display title/artist tie using earliest firstSeen', () {
      final earlier = now.subtract(const Duration(hours: 4));
      final later = now.subtract(const Duration(hours: 1));

      final result = mergeTrending(
        [
          TrendSighting(
            title: 'Later Display',
            artist: 'Artist A',
            source: 'source2',
            mentions: 10,
            firstSeen: later,
          ),
          TrendSighting(
            title: 'Later Display [Remix]',
            artist: 'Artist A',
            source: 'source1',
            mentions: 10,
            firstSeen: earlier,
          ),
        ],
        now: now,
      );

      expect(result, hasLength(1));
      expect(result.single.title, equals('Later Display [Remix]'));
      expect(result.single.firstSeen, equals(earlier));
    });

    test('computes heat formula accurately and clamps future firstSeen ageHours to 0', () {
      final twoHoursAgo = now.subtract(const Duration(hours: 2));
      final futureTime = now.add(const Duration(hours: 3));

      final result = mergeTrending(
        [
          TrendSighting(
            title: 'Track Past',
            artist: 'Artist 1',
            source: 's1',
            mentions: 6,
            firstSeen: twoHoursAgo,
          ),
          TrendSighting(
            title: 'Track Past',
            artist: 'Artist 1',
            source: 's2',
            mentions: 4,
            firstSeen: now,
          ),
          TrendSighting(
            title: 'Track Future',
            artist: 'Artist 2',
            source: 's1',
            mentions: 8,
            firstSeen: futureTime,
          ),
        ],
        now: now,
      );

      final pastTrend = result.firstWhere((e) => e.title == 'Track Past');
      // totalMentions = 10, sources = 2, ageHours = 2.0
      // heat = (10 * (1 + 0.5 * 1)) / pow(2 + 2, 1.5) = 15 / 8 = 1.875
      expect(pastTrend.heat, closeTo(15.0 / math.pow(4.0, 1.5), 1e-9));

      final futureTrend = result.firstWhere((e) => e.title == 'Track Future');
      // totalMentions = 8, sources = 1, ageHours clamped to 0.0
      // heat = (8 * 1.0) / pow(0 + 2, 1.5) = 8 / sqrt(8)
      expect(futureTrend.heat, closeTo(8.0 / math.pow(2.0, 1.5), 1e-9));
    });

    test('sorts by heat desc, then totalMentions desc, then title asc', () {
      final result = mergeTrending(
        [
          TrendSighting(
            title: 'Zebra',
            artist: 'A',
            source: 's1',
            mentions: 10,
            firstSeen: now,
          ),
          TrendSighting(
            title: 'Alpha',
            artist: 'B',
            source: 's1',
            mentions: 10,
            firstSeen: now,
          ),
          TrendSighting(
            title: 'Boosted Multi-Source',
            artist: 'C',
            source: 's1',
            mentions: 5,
            firstSeen: now,
          ),
          TrendSighting(
            title: 'Boosted Multi-Source',
            artist: 'C',
            source: 's2',
            mentions: 5,
            firstSeen: now,
          ),
        ],
        now: now,
      );

      expect(
        result.map((e) => e.title),
        equals(['Boosted Multi-Source', 'Alpha', 'Zebra']),
      );
    });

    test('respects limit parameter', () {
      final items = List<TrendSighting>.generate(10, (i) {
        return TrendSighting(
          title: 'Song $i',
          artist: 'Artist $i',
          source: 'worker',
          mentions: i + 1,
          firstSeen: now,
        );
      });

      final result = mergeTrending(items, now: now, limit: 3);
      expect(result, hasLength(3));
      expect(result.map((e) => e.title), equals(['Song 9', 'Song 8', 'Song 7']));
    });

    test('merges 2,000 trending items quickly', () {
      final items = List<TrendSighting>.generate(2000, (i) {
        return TrendSighting(
          title: 'Track ${i % 250}',
          artist: 'Artist ${i % 80}',
          source: 'telegram:ch_${i % 5}',
          mentions: (i % 7) + 1,
          firstSeen: now.subtract(Duration(minutes: i % 300)),
        );
      });

      final sw = Stopwatch()..start();
      final result = mergeTrending(items, now: now, limit: 50);
      sw.stop();

      expect(result, hasLength(50));
      expect(sw.elapsedMilliseconds, lessThan(50));
    });
  });
}
