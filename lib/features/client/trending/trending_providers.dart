import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';

import 'trending_repository.dart';

/// Null when NOVA_API_BASE is empty: the trending section hides itself.
final trendingRepositoryProvider = Provider<TrendingRepository?>((ref) {
  final config = ref.watch(starsConfigProvider);
  if (config == null) return null;
  final repo = TrendingRepository(
    baseUrl: config.baseUrl,
    appKey: config.appKey,
  );
  ref.onDispose(repo.close);
  return repo;
});

class TrendingRegionNotifier extends Notifier<TrendingRegion> {
  @override
  TrendingRegion build() => TrendingRegion.iran;
  void set(TrendingRegion region) => state = region;
}

final trendingRegionProvider =
    NotifierProvider<TrendingRegionNotifier, TrendingRegion>(
      TrendingRegionNotifier.new,
    );

Duration? _noRetry(int count, Object error) => null;

final trendingProvider = FutureProvider<TrendingList?>((ref) {
  final repo = ref.watch(trendingRepositoryProvider);
  if (repo == null) return null;
  return repo.fetch(ref.watch(trendingRegionProvider));
}, retry: _noRetry);

/// One region's list, independent of the selected tab: the Client Home
/// shows "Trending today" (Iran / Global tabs) and "Telegram remixes"
/// (the remix list) at the same time. Null when the Worker is not set.
final trendingByRegionProvider =
    FutureProvider.family<TrendingList?, TrendingRegion>((ref, region) {
      final repo = ref.watch(trendingRepositoryProvider);
      if (repo == null) return null;
      return repo.fetch(region);
    }, retry: _noRetry);
