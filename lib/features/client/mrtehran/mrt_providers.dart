import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';

import '../data/models/client_models.dart';
import '../data/radio_queue_builder.dart';
import 'mrt_models.dart';
import 'mrt_repository.dart';

/// MrTehran is switched off in this build: no source option, no
/// MrTehran-first Iran trending or Persian moods (YouTube Music only).
const bool kMrTehranEnabled = false;

/// Null when MrTehran is disabled or NOVA_API_BASE is empty: the MrTehran
/// source hides itself.
final mrtRepositoryProvider = Provider<MrtRepository?>((ref) {
  if (!kMrTehranEnabled) return null;
  final config = ref.watch(starsConfigProvider);
  if (config == null) return null;
  final devices = ref.watch(deviceIdStoreProvider);
  final repo = MrtRepository(
    baseUrl: config.baseUrl,
    appKey: config.appKey,
    deviceId: devices.get,
  );
  ref.onDispose(repo.close);
  return repo;
});

/// MrTehran is the selected Client source (the third switch option).
class MrtSelectedNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool value) => state = value;
}

final mrtSelectedProvider = NotifierProvider<MrtSelectedNotifier, bool>(
  MrtSelectedNotifier.new,
);

Duration? _noRetry(int count, Object error) => null;

final mrtHomeProvider = FutureProvider<MrtHome?>((ref) {
  final repo = ref.watch(mrtRepositoryProvider);
  if (repo == null) return null;
  return repo.home();
}, retry: _noRetry);

final mrtSearchProvider = FutureProvider.autoDispose
    .family<MrtSearchResults?, String>((ref, query) {
      final repo = ref.watch(mrtRepositoryProvider);
      if (repo == null || query.trim().isEmpty) return null;
      return repo.search(query);
    }, retry: _noRetry);

final mrtArtistProvider = FutureProvider.autoDispose
    .family<MrtArtistPage, String>((ref, id) {
      final repo = ref.watch(mrtRepositoryProvider);
      if (repo == null) {
        throw const MrtException(MrtFailure.notConfigured);
      }
      return repo.artist(id);
    }, retry: _noRetry);

/// The tracks of a MrTehran list opened in the playlist page
/// ([ClientPlaylist.mrtId] `pl:<id>` / `al:<id>`).
Future<List<ClientTrack>> loadMrtList(MrtRepository repo, String mrtId) async {
  final id = mrtId.substring(3);
  final tracks = await repo.allTracks(
    (p) => mrtId.startsWith('al:')
        ? repo.album(id, page: p)
        : repo.playlist(id, page: p),
  );
  return [for (final t in tracks) t.toClientTrack()];
}

/// MrTehran songs for [query] as playable Client tracks (Iran trending,
/// Persian moods). Throws [MrtException] when MrTehran cannot answer, so the
/// caller can fall back to YouTube Music.
Future<List<ClientTrack>> mrtSongs(MrtRepository repo, String query) async {
  final r = await repo.search(query);
  return [for (final t in r.tracks) t.toClientTrack()];
}

/// The MrTehran result that is [wanted] (same normalized title, and the
/// same artist when [wanted] names one), or null.
ClientTrack? pickMrtMatch(ClientTrack wanted, List<ClientTrack> results) {
  final title = normalizeQueueKey(
    wanted.title.replaceAll(RegExp(r'\(remix\)', caseSensitive: false), ''),
  );
  if (title.isEmpty) return null;
  final artist = normalizeQueueKey(wanted.primaryArtist);
  for (final r in results) {
    if (!r.isDirect) continue;
    final t = normalizeQueueKey(r.title);
    if (t != title && !(t.startsWith(title) && title.length >= 4)) continue;
    if (artist.isEmpty) return r;
    final a = normalizeQueueKey(r.artistLine);
    if (a.contains(artist) || artist.contains(a) && a.isNotEmpty) return r;
  }
  return null;
}

/// Search text in Persian script or naming Persian music: the Iran parts
/// of Client, where MrTehran is tried first.
bool isIranQuery(String q) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(q) ||
    RegExp(r'persian|iran|farsi', caseSensitive: false).hasMatch(q);
