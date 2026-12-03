import 'package:nova_player/features/client/config/client_gate.dart';
// Weekly stars / "Top of the week" providers. Hand-written Notifier /
// AsyncNotifier like the Client engine (no codegen).
//
// Everything here is inert when NOVA_API_BASE is empty:
// starsRepositoryProvider is null and the UI hides itself.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/features/client/config/client_config.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/library/domain/models/models.dart';

import '../data/device_id_store.dart';
import '../data/star_models.dart';
import '../data/stars_repository.dart';

@immutable
class StarsConfig {
  const StarsConfig({required this.baseUrl, required this.appKey});
  final String baseUrl;
  final String appKey;
}

/// From --dart-define NOVA_API_BASE / NOVA_APP_KEY; null hides the feature.
final starsConfigProvider = Provider<StarsConfig?>(
  (ref) => kClientEnabled && ClientConfig.starsEnabled
      ? const StarsConfig(
          baseUrl: ClientConfig.novaApiBase,
          appKey: ClientConfig.novaAppKey,
        )
      : null,
);

final deviceIdStoreProvider = Provider<DeviceIdStore>((ref) => DeviceIdStore());

final starsRepositoryProvider = Provider<StarsRepository?>((ref) {
  final config = ref.watch(starsConfigProvider);
  if (config == null) return null;
  final devices = ref.watch(deviceIdStoreProvider);
  final repo = StarsRepository(
    baseUrl: config.baseUrl,
    appKey: config.appKey,
    deviceId: devices.get,
  );
  ref.onDispose(repo.close);
  return repo;
});

final starsEnabledProvider = Provider<bool>(
  (ref) => ref.watch(starsRepositoryProvider) != null,
);

/// Clock, overridable in tests (week rollover).
final starsClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---- Track ids --------------------------------------------------------------

StarTrack starTrackForSong(Song song) =>
    StarTrack.local(title: song.title, artist: song.artist);

/// Online tracks use their YouTube id; null when the track has none.
StarTrack? starTrackForClientTrack(ClientTrack track) {
  final id = track.ytVideoId;
  if (id == null || id.isEmpty) return null;
  return StarTrack.youtube(
    videoId: id,
    title: track.title,
    artist: track.artistLine,
    artwork: track.artworkUrl,
  );
}

// ---- This device's stars ----------------------------------------------------

@immutable
class StarredState {
  const StarredState({this.starred = const {}, this.busy = const {}});

  /// Known starred flags for this week, by trackId. Missing = not fetched.
  final Map<String, bool> starred;

  /// Track ids with a star/unstar request in flight.
  final Set<String> busy;

  bool isStarred(String trackId) => starred[trackId] ?? false;
  bool isBusy(String trackId) => busy.contains(trackId);
}

class StarredNotifier extends Notifier<StarredState> {
  final Set<String> _queued = {};
  final Set<String> _requested = {};
  Timer? _flush;
  DateTime? _week;

  /// Status requests are coalesced for this long (a list scrolling into
  /// view asks once, not once per row).
  static const statusDebounce = Duration(milliseconds: 150);

  @override
  StarredState build() {
    ref.watch(starsRepositoryProvider);
    ref.onDispose(() => _flush?.cancel());
    _week = tehranWeekStart(ref.read(starsClockProvider)());
    _queued.clear();
    _requested.clear();
    return const StarredState();
  }

  /// Stars reset every Saturday 00:00 Tehran: forget last week's flags.
  void _rolloverIfNeeded() {
    final week = tehranWeekStart(ref.read(starsClockProvider)());
    if (week != _week) {
      _week = week;
      _requested.clear();
      state = StarredState(busy: state.busy);
    }
  }

  /// Makes sure [trackId]'s flag gets fetched. Safe to call from build:
  /// it only queues, and the state changes later in a timer.
  void ensure(String trackId) => ensureAll([trackId]);

  void ensureAll(Iterable<String> trackIds) {
    if (ref.read(starsRepositoryProvider) == null) return;
    var added = false;
    for (final id in trackIds) {
      if (_requested.contains(id) || !kStarTrackIdPattern.hasMatch(id)) {
        continue;
      }
      _queued.add(id);
      added = true;
    }
    if (!added) return;
    _flush ??= Timer(statusDebounce, _fetchQueued);
  }

  Future<void> _fetchQueued() async {
    _flush = null;
    final repo = ref.read(starsRepositoryProvider);
    if (repo == null || _queued.isEmpty) return;
    _rolloverIfNeeded();
    final ids = _queued.toList();
    _queued.clear();
    _requested.addAll(ids);
    try {
      final flags = await repo.status(ids);
      if (!ref.mounted) return;
      // A toggle that finished meanwhile is newer than this status.
      final merged = {...state.starred};
      flags.forEach((id, v) {
        if (!state.busy.contains(id)) merged[id] = v;
      });
      state = StarredState(starred: merged, busy: state.busy);
    } catch (e) {
      // Unknown stays "not starred"; let a later ensure() retry.
      _requested.removeAll(ids);
      debugPrint('stars: status failed: $e');
    }
  }

  /// Optimistically flips the star, then confirms with the Worker. On
  /// failure the flag rolls back and the error is returned for the UI.
  Future<StarsException?> toggle(StarTrack track) async {
    final repo = ref.read(starsRepositoryProvider);
    if (repo == null || state.isBusy(track.trackId)) return null;
    _rolloverIfNeeded();
    final id = track.trackId;
    final was = state.isStarred(id);
    state = StarredState(
      starred: {...state.starred, id: !was},
      busy: {...state.busy, id},
    );
    try {
      final result = was ? await repo.unstar(id) : await repo.star(track);
      if (!ref.mounted) return null;
      state = StarredState(
        starred: {...state.starred, id: result.starred},
        busy: {...state.busy}..remove(id),
      );
      _requested.add(id);
      // The ranking changed; refetch it only if something shows it.
      if (ref.exists(topWeekProvider)) ref.invalidate(topWeekProvider);
      return null;
    } on StarsException catch (e) {
      if (ref.mounted) {
        state = StarredState(
          starred: {...state.starred, id: was},
          busy: {...state.busy}..remove(id),
        );
      }
      return e;
    } catch (e) {
      if (ref.mounted) {
        state = StarredState(
          starred: {...state.starred, id: was},
          busy: {...state.busy}..remove(id),
        );
      }
      return StarsException(StarsErrorKind.network, message: '$e');
    }
  }
}

final starredProvider = NotifierProvider<StarredNotifier, StarredState>(
  StarredNotifier.new,
);

// ---- Top of the week --------------------------------------------------------

class TopWeekNotifier extends AsyncNotifier<TopWeek?> {
  static const limit = 50;

  @override
  Future<TopWeek?> build() async {
    final repo = ref.watch(starsRepositoryProvider);
    if (repo == null) return null;
    final week = await repo.topWeek(limit: limit);
    if (ref.mounted) {
      ref
          .read(starredProvider.notifier)
          .ensureAll(week.items.map((i) => i.trackId));
    }
    return week;
  }

  /// Pull-to-refresh: keeps the old list visible while loading.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

Duration? _noRetry(int count, Object error) => null;

final topWeekProvider = AsyncNotifierProvider<TopWeekNotifier, TopWeek?>(
  TopWeekNotifier.new,
  retry: _noRetry,
);
