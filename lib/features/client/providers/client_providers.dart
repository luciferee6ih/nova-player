// Riverpod 3 providers for the online Client engine.
//
// Written as plain Notifier/AsyncNotifier providers (no codegen) so adding
// them does not require regenerating the app's existing *.g.dart files.
// No UI consumes them yet.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/client_config.dart';
import '../data/models/client_models.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/stream_repository.dart';
import '../services/connectivity_service.dart';
import '../sources/spotify_auth.dart';
import '../sources/spotify_client.dart';
import '../sources/track_matcher.dart';
import '../sources/ytm_client.dart';
import '../sources/ytm_stream_resolver.dart';

/// Thrown by online providers while the device is offline.
class ClientOfflineException implements Exception {
  const ClientOfflineException();
  @override
  String toString() => 'ClientOfflineException';
}

/// Network calls are not retried automatically by Riverpod; screens offer an
/// explicit refresh instead (automatic retries would hammer InnerTube).
Duration? _noRetry(int count, Object error) => null;

// ---- Sources & repositories -------------------------------------------------

final ytmClientProvider = Provider<YtmClient>((ref) {
  final c = YtmClient();
  ref.onDispose(c.close);
  return c;
});

final spotifyTokenStoreProvider = Provider<SpotifyTokenStore>(
  (ref) => InMemoryTokenStore(),
);

final spotifyAuthProvider = Provider<SpotifyAuth>(
  (ref) => SpotifyAuth(
    clientId: ClientConfig.spotifyClientId,
    redirectUri: ClientConfig.spotifyRedirectUri,
    scopes: ClientConfig.spotifyScopes,
  ),
);

/// Null when no SPOTIFY_CLIENT_ID was compiled in.
final spotifyClientProvider = Provider<SpotifyClient?>((ref) {
  final auth = ref.watch(spotifyAuthProvider);
  if (!auth.isConfigured) return null;
  final c = SpotifyClient(
    auth: auth,
    tokenStore: ref.watch(spotifyTokenStoreProvider),
  );
  ref.onDispose(c.close);
  return c;
});

final ytmCatalogSourceProvider = Provider<YtmCatalogSource>(
  (ref) => YtmClientSource(ref.watch(ytmClientProvider)),
);

final spotifyCatalogSourceProvider = Provider<SpotifyCatalogSource?>((ref) {
  final c = ref.watch(spotifyClientProvider);
  return c == null ? null : SpotifyClientSource(c);
});

final trackMatcherProvider = Provider<TrackMatcher>((ref) {
  final ytm = ref.watch(ytmCatalogSourceProvider);
  return TrackMatcher(searchSongs: ytm.searchSongs);
});

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(
    ytm: ref.watch(ytmCatalogSourceProvider),
    spotify: ref.watch(spotifyCatalogSourceProvider),
    matcher: ref.watch(trackMatcherProvider),
  ),
);

final audioStreamResolverProvider = Provider<AudioStreamResolver>((ref) {
  final r = YoutubeExplodeResolver();
  ref.onDispose(r.close);
  return r;
});

final streamRepositoryProvider = Provider<StreamRepository>(
  (ref) => StreamRepository(
    resolver: ref.watch(audioStreamResolverProvider),
    matcher: ref.watch(trackMatcherProvider),
  ),
);

/// Whether Spotify is compiled in *and* signed in.
final spotifyAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(catalogRepositoryProvider).spotifyAvailable,
  retry: _noRetry,
);

// ---- Connectivity -------------------------------------------------------------

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final s = LookupConnectivityService();
  ref.onDispose(s.dispose);
  return s;
});

final networkKindProvider = StreamProvider<NetworkKind>(
  (ref) => ref.watch(connectivityServiceProvider).watch(),
  retry: _noRetry,
);

/// True only when connectivity is known to be down (unknown ⇒ online, so
/// the first frame does not flash an offline banner).
final clientOfflineProvider = Provider<bool>(
  (ref) => ref.watch(networkKindProvider).value == NetworkKind.none,
);

// ---- Preferences (in memory; persistence is a later task) ---------------------

class AudioQualityPrefsNotifier extends Notifier<AudioQualityPrefs> {
  @override
  AudioQualityPrefs build() => const AudioQualityPrefs();
  void setWifi(AudioQuality q) => state = state.copyWith(wifi: q);
  void setMobile(AudioQuality q) => state = state.copyWith(mobile: q);
}

final audioQualityPrefsProvider =
    NotifierProvider<AudioQualityPrefsNotifier, AudioQualityPrefs>(
      AudioQualityPrefsNotifier.new,
    );

/// The quality to request right now, from the network kind.
final currentAudioQualityProvider = Provider<AudioQuality>((ref) {
  final prefs = ref.watch(audioQualityPrefsProvider);
  final kind = ref.watch(networkKindProvider).value ?? NetworkKind.wifi;
  return prefs.forNetwork(kind);
});

class SourceFilterNotifier extends Notifier<SourceFilter> {
  @override
  SourceFilter build() => SourceFilter.all;
  void set(SourceFilter f) => state = f;
}

final sourceFilterProvider =
    NotifierProvider<SourceFilterNotifier, SourceFilter>(
      SourceFilterNotifier.new,
    );

class MoodFilterNotifier extends Notifier<ClientMood?> {
  @override
  ClientMood? build() => null;
  void select(ClientMood? mood) => state = mood;
  void clear() => state = null;
}

final moodFilterProvider = NotifierProvider<MoodFilterNotifier, ClientMood?>(
  MoodFilterNotifier.new,
);

// ---- Feed -------------------------------------------------------------------

final moodsProvider = FutureProvider<List<ClientMood>>((ref) {
  if (ref.watch(clientOfflineProvider)) throw const ClientOfflineException();
  return ref.watch(catalogRepositoryProvider).moods();
}, retry: _noRetry);

/// Home feed, or the shelves of the selected mood when one is chosen.
class FeedNotifier extends AsyncNotifier<List<ClientSection>> {
  @override
  Future<List<ClientSection>> build() {
    if (ref.watch(clientOfflineProvider)) throw const ClientOfflineException();
    final repo = ref.watch(catalogRepositoryProvider);
    final mood = ref.watch(moodFilterProvider);
    return mood == null ? repo.home() : repo.mood(mood);
  }

  /// Pull-to-refresh: keeps showing the old shelves while loading.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final feedProvider = AsyncNotifierProvider<FeedNotifier, List<ClientSection>>(
  FeedNotifier.new,
  retry: _noRetry,
);

// ---- Search -----------------------------------------------------------------

/// Debounce applied to search (overridable in tests).
final searchDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 350),
);

/// Debounce applied to typeahead suggestions.
final suggestionsDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 150),
);

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';
  void set(String q) => state = q;
  void clear() => state = '';
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

/// Waits [delay]; returns false when the provider was rebuilt or disposed in
/// the meantime (a newer keystroke superseded this one).
Future<bool> _debounce(Ref ref, Duration delay) async {
  if (delay > Duration.zero) await Future<void>.delayed(delay);
  return ref.mounted;
}

/// Debounced merged search for the current query and source filter.
class SearchNotifier extends AsyncNotifier<ClientSearchResults> {
  @override
  Future<ClientSearchResults> build() async {
    final query = ref.watch(searchQueryProvider).trim();
    final filter = ref.watch(sourceFilterProvider);
    final offline = ref.watch(clientOfflineProvider);
    if (query.isEmpty) return ClientSearchResults.empty;
    if (offline) throw const ClientOfflineException();
    final repo = ref.watch(catalogRepositoryProvider);
    if (!await _debounce(ref, ref.read(searchDebounceProvider))) {
      // Superseded: this result is never shown.
      return ClientSearchResults.empty;
    }
    return repo.search(query, filter: filter);
  }
}

final searchResultsProvider =
    AsyncNotifierProvider<SearchNotifier, ClientSearchResults>(
      SearchNotifier.new,
      retry: _noRetry,
    );

class SuggestionsNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async {
    final query = ref.watch(searchQueryProvider).trim();
    if (query.isEmpty || ref.watch(clientOfflineProvider)) return const [];
    final repo = ref.watch(catalogRepositoryProvider);
    if (!await _debounce(ref, ref.read(suggestionsDebounceProvider))) {
      return const [];
    }
    return repo.suggestions(query);
  }
}

final searchSuggestionsProvider =
    AsyncNotifierProvider<SuggestionsNotifier, List<String>>(
      SuggestionsNotifier.new,
      retry: _noRetry,
    );
