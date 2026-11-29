// The user's own Spotify Client ID: persistence, override of the build
// default, and the sign-in hand-off to the browser.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/config/client_config.dart';
import 'package:nova_player/features/client/data/spotify_prefs_store.dart';
import 'package:nova_player/features/client/providers/client_providers.dart';
import 'package:nova_player/features/client/providers/spotify_connect_providers.dart';
import 'package:nova_player/features/client/services/deep_link_service.dart';
import 'package:nova_player/features/client/sources/spotify_auth.dart';

/// LocalJsonStore stand-in: same JSON round trip, in memory.
class MemJson {
  final Map<String, dynamic> data = {};
  Future<dynamic> read(String k) async => data[k];
  dynamic readSync(String k) => data[k];
  Future<void> write(String k, dynamic v) async => data[k] = v;

  LocalJsonSpotifyPrefsStore store() =>
      LocalJsonSpotifyPrefsStore(read: read, readSync: readSync, write: write);
}

class FakeLinks implements DeepLinkSource {
  final controller = StreamController<Uri>.broadcast();
  @override
  Stream<Uri> get links => controller.stream;
  @override
  Future<Uri?> takeInitialLink() async => null;
}

ProviderContainer _container(
  MemJson mem, {
  List<Uri>? launched,
  FakeLinks? links,
  SpotifyTokenStore? tokens,
}) {
  final c = ProviderContainer(
    overrides: [
      spotifyPrefsStoreProvider.overrideWithValue(mem.store()),
      deepLinkSourceProvider.overrideWithValue(links ?? FakeLinks()),
      externalUrlLauncherProvider.overrideWithValue((u) async {
        launched?.add(u);
        return true;
      }),
      if (tokens != null) spotifyTokenStoreProvider.overrideWithValue(tokens),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('falls back to the build default when nothing is stored', () {
    final c = _container(MemJson());
    expect(c.read(spotifyClientIdProvider), ClientConfig.spotifyClientId);
    expect(
      c.read(spotifyAuthProvider).isConfigured,
      ClientConfig.spotifyEnabled,
    );
  });

  test(
    'a stored ID overrides the build default and survives restarts',
    () async {
      final mem = MemJson();
      final c1 = _container(mem);
      await c1.read(spotifyClientIdProvider.notifier).set('  user-app-id  ');
      expect(c1.read(spotifyClientIdProvider), 'user-app-id');
      expect(c1.read(spotifyAuthProvider).clientId, 'user-app-id');
      expect(c1.read(spotifyClientProvider), isNotNull);
      expect(mem.data[LocalJsonSpotifyPrefsStore.storeKey], {
        'clientId': 'user-app-id',
      });

      // "Restart": a new container over the same storage.
      final c2 = _container(mem);
      expect(c2.read(spotifyClientIdProvider), 'user-app-id');
    },
  );

  test('async load applies a stored ID that was not preloaded', () async {
    final mem = MemJson();
    final store = LocalJsonSpotifyPrefsStore(
      read: mem.read,
      readSync: (_) => null, // not preloaded
      write: mem.write,
    );
    mem.data[LocalJsonSpotifyPrefsStore.storeKey] = {'clientId': 'late-id'};
    final c = ProviderContainer(
      overrides: [spotifyPrefsStoreProvider.overrideWithValue(store)],
    );
    addTearDown(c.dispose);
    c.read(spotifyClientIdProvider);
    await pumpEventQueue();
    expect(c.read(spotifyClientIdProvider), 'late-id');
  });

  test(
    'changing the ID drops tokens issued to the old app; clearing restores default',
    () async {
      final tokens = InMemoryTokenStore();
      final c = _container(MemJson(), tokens: tokens);
      final n = c.read(spotifyClientIdProvider.notifier);
      await n.set('first');
      await tokens.write(
        SpotifyToken(accessToken: 'a', expiresAt: DateTime(2100)),
      );
      await n.set('first');
      expect(await tokens.read(), isNotNull, reason: 'same ID keeps the token');
      await n.set('second');
      expect(await tokens.read(), isNull);
      await n.set('');
      expect(c.read(spotifyClientIdProvider), ClientConfig.spotifyClientId);
    },
  );

  test('pending sign-in round-trips through JSON', () async {
    final mem = MemJson();
    final s = mem.store();
    final p = PendingSpotifyAuth(
      clientId: 'id',
      verifier: 'v' * 64,
      state: 's' * 43,
      createdAt: DateTime.utc(2026, 11, 29, 19),
    );
    await s.writePending(p);
    final back = await s.readPending();
    expect(back!.clientId, 'id');
    expect(back.verifier, p.verifier);
    expect(back.createdAt.toUtc(), p.createdAt);
    expect(back.isExpired(DateTime.utc(2026, 11, 29, 19, 10)), isFalse);
    expect(back.isExpired(DateTime.utc(2026, 11, 29, 19, 30)), isTrue);
    await s.clearPending();
    expect(await s.readPending(), isNull);
  });

  test(
    'signIn saves the ID, stores the attempt and opens Spotify with PKCE',
    () async {
      final mem = MemJson();
      final launched = <Uri>[];
      final c = _container(mem, launched: launched);
      final sub = c.listen(spotifyConnectProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(spotifyConnectProvider.notifier).signIn(' my-client ');
      expect(c.read(spotifyClientIdProvider), 'my-client');
      expect(c.read(spotifyConnectProvider).signingIn, isTrue);
      expect(launched, hasLength(1));
      final q = launched.single.queryParameters;
      expect(launched.single.host, 'accounts.spotify.com');
      expect(q['client_id'], 'my-client');
      expect(q['redirect_uri'], ClientConfig.spotifyRedirectUri);
      expect(q['code_challenge_method'], 'S256');
      final pending = await mem.store().readPending();
      expect(pending!.state, q['state']);
      expect(Pkce.challengeFor(pending.verifier), q['code_challenge']);
    },
  );

  test(
    'a redirect with the wrong state is rejected, the user is told',
    () async {
      final mem = MemJson();
      final links = FakeLinks();
      final c = _container(mem, launched: [], links: links);
      final sub = c.listen(spotifyConnectProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(spotifyConnectProvider.notifier).signIn('id');
      links.controller.add(
        Uri.parse('novaplayer://spotify-auth?code=x&state=forged'),
      );
      await pumpEventQueue();
      final s = c.read(spotifyConnectProvider);
      expect(s.signingIn, isFalse);
      expect(s.error, SpotifyConnectError.expired);
      expect(s.connected, isFalse);
    },
  );

  test('a denied redirect reports denied and clears the attempt', () async {
    final mem = MemJson();
    final launched = <Uri>[];
    final links = FakeLinks();
    final c = _container(mem, launched: launched, links: links);
    final sub = c.listen(spotifyConnectProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(spotifyConnectProvider.notifier).signIn('id');
    final state = launched.single.queryParameters['state'];
    links.controller.add(
      Uri.parse('novaplayer://spotify-auth?error=access_denied&state=$state'),
    );
    await pumpEventQueue();
    expect(c.read(spotifyConnectProvider).error, SpotifyConnectError.denied);
    expect(await mem.store().readPending(), isNull);
  });

  test('other novaplayer links are ignored', () async {
    final links = FakeLinks();
    final c = _container(MemJson(), launched: [], links: links);
    final sub = c.listen(spotifyConnectProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(spotifyConnectProvider.notifier).signIn('id');
    links.controller.add(Uri.parse('novaplayer://something-else?state=x'));
    await pumpEventQueue();
    expect(c.read(spotifyConnectProvider).signingIn, isTrue);
    expect(c.read(spotifyConnectProvider).error, isNull);
  });
}
