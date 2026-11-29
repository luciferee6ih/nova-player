// Optional read-only smoke test against the deployed Worker. Skipped unless
// both env vars are set; the key is never stored in the repo:
//
//   NOVA_LIVE_BASE=https://... NOVA_LIVE_KEY=... flutter test test/stars/stars_live_smoke_test.dart
@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/stars/data/device_id_store.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';

void main() {
  final base = Platform.environment['NOVA_LIVE_BASE'] ?? '';
  final key = Platform.environment['NOVA_LIVE_KEY'] ?? '';
  final skip = base.isEmpty || key.isEmpty
      ? 'set NOVA_LIVE_BASE and NOVA_LIVE_KEY to run'
      : null;
  final device = generateUuidV4();

  StarsRepository repo() =>
      StarsRepository(baseUrl: base, appKey: key, deviceId: () async => device);

  test('top-week answers with the current Tehran week', () async {
    final w = await repo().topWeek(limit: 5);
    expect(w.weekStart, tehranWeekStart(DateTime.now()));
    expect(w.weekEnd.difference(w.weekStart), const Duration(days: 7));
    expect(w.items.length, lessThanOrEqualTo(5));
  }, skip: skip);

  test('status for a fresh device is all false', () async {
    final flags = await repo().status(['yt:dQw4w9WgXcQ', 'lc:smoke']);
    expect(flags, {'yt:dQw4w9WgXcQ': false, 'lc:smoke': false});
  }, skip: skip);

  test('a wrong key is unauthorized', () async {
    final bad = StarsRepository(
      baseUrl: base,
      appKey: 'wrong',
      deviceId: () async => device,
    );
    await expectLater(
      bad.topWeek(),
      throwsA(
        isA<StarsException>().having(
          (e) => e.kind,
          'kind',
          StarsErrorKind.unauthorized,
        ),
      ),
    );
  }, skip: skip);
}
