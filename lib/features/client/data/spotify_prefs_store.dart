// Local, non-secret Spotify settings: the user's own Client ID and the one
// sign-in attempt in flight.
//
// Kept in LocalJsonStore like the other small settings (no Isar migration).
// Neither value is a credential: a Client ID is public by design with PKCE,
// and the pending verifier is single-use, expires with the authorization
// code (about ten minutes) and is cleared as soon as the redirect comes back.
// Access/refresh tokens are NOT stored here; see SpotifyTokenStore.

import 'package:nova_player/core/services/storage/local_json_store.dart';

/// A sign-in that opened the browser and is waiting for the redirect.
///
/// Persisted so a redirect still completes when MIUI (or any aggressive
/// task killer) reclaimed the app while the user was in the browser.
class PendingSpotifyAuth {
  const PendingSpotifyAuth({
    required this.clientId,
    required this.verifier,
    required this.state,
    required this.createdAt,
  });

  final String clientId;
  final String verifier;
  final String state;
  final DateTime createdAt;

  /// Spotify authorization codes live about ten minutes.
  static const maxAge = Duration(minutes: 15);

  bool isExpired([DateTime? now]) =>
      (now ?? DateTime.now()).difference(createdAt) > maxAge;

  Map<String, dynamic> toJson() => {
    'clientId': clientId,
    'verifier': verifier,
    'state': state,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  static PendingSpotifyAuth? fromJson(Object? json) {
    if (json is! Map) return null;
    final clientId = json['clientId'];
    final verifier = json['verifier'];
    final state = json['state'];
    final created = DateTime.tryParse('${json['createdAt']}');
    if (clientId is! String ||
        verifier is! String ||
        state is! String ||
        created == null) {
      return null;
    }
    return PendingSpotifyAuth(
      clientId: clientId,
      verifier: verifier,
      state: state,
      createdAt: created.toLocal(),
    );
  }
}

abstract interface class SpotifyPrefsStore {
  /// The stored Client ID if it is already in memory (preloaded at startup).
  String? readClientIdSync();
  Future<String?> readClientId();
  Future<void> writeClientId(String? clientId);

  Future<PendingSpotifyAuth?> readPending();
  Future<void> writePending(PendingSpotifyAuth pending);
  Future<void> clearPending();
}

typedef JsonRead = Future<dynamic> Function(String key);
typedef JsonReadSync = dynamic Function(String key);
typedef JsonWrite = Future<void> Function(String key, dynamic value);

/// [SpotifyPrefsStore] on top of [LocalJsonStore]. The store functions are
/// injectable so tests run without path_provider.
class LocalJsonSpotifyPrefsStore implements SpotifyPrefsStore {
  LocalJsonSpotifyPrefsStore({
    JsonRead? read,
    JsonReadSync? readSync,
    JsonWrite? write,
  }) : _read = read ?? LocalJsonStore.read,
       _readSync = readSync ?? LocalJsonStore.readSync,
       _write = write ?? LocalJsonStore.write;

  /// Preloaded at startup (main.dart) so the Client ID is there on frame one.
  static const storeKey = 'spotify_client_v1';
  static const pendingKey = 'spotify_pending_auth_v1';

  final JsonRead _read;
  final JsonReadSync _readSync;
  final JsonWrite _write;

  static String? _idFrom(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['clientId'];
    return id is String && id.trim().isNotEmpty ? id.trim() : null;
  }

  @override
  String? readClientIdSync() => _idFrom(_readSync(storeKey));

  @override
  Future<String?> readClientId() async => _idFrom(await _read(storeKey));

  @override
  Future<void> writeClientId(String? clientId) =>
      _write(storeKey, {'clientId': clientId?.trim() ?? ''});

  @override
  Future<PendingSpotifyAuth?> readPending() async =>
      PendingSpotifyAuth.fromJson(await _read(pendingKey));

  @override
  Future<void> writePending(PendingSpotifyAuth pending) =>
      _write(pendingKey, pending.toJson());

  // Written as an empty object rather than deleted: one code path, and an
  // empty map reads back as "nothing pending".
  @override
  Future<void> clearPending() => _write(pendingKey, const <String, dynamic>{});
}
