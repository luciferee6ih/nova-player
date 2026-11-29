// Spotify sign-in for the Connect Spotify screen: the user's own Client ID,
// Authorization Code + PKCE in the system browser, and the
// novaplayer://spotify-auth redirect coming back through DeepLinkSource.
//
// Hand-written Notifier like the rest of the Client providers.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/client_config.dart';
import '../data/spotify_prefs_store.dart';
import '../services/deep_link_service.dart';
import '../sources/spotify_auth.dart';
import '../sources/spotify_client.dart';
import 'client_providers.dart';

/// Opens the authorize page; returns false when no browser took it.
typedef ExternalUrlLauncher = Future<bool> Function(Uri url);

Future<bool> _launchExternal(Uri url) async {
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('spotify: launch failed: $e');
    return false;
  }
}

final externalUrlLauncherProvider = Provider<ExternalUrlLauncher>(
  (ref) => _launchExternal,
);

final deepLinkSourceProvider = Provider<DeepLinkSource>((ref) {
  final source = createDeepLinkSource();
  if (source is MethodChannelDeepLinkSource) ref.onDispose(source.dispose);
  return source;
});

enum SpotifyConnectError {
  /// No browser could open the Spotify page.
  browser,

  /// Spotify answered with an error or the user denied access.
  denied,

  /// Token exchange or profile request failed (network, wrong Client ID,
  /// redirect URI not registered...).
  failed,

  /// The redirect came back too late or did not match the attempt.
  expired,
}

@immutable
class SpotifyConnectState {
  const SpotifyConnectState({this.signingIn = false, this.profile, this.error});

  final bool signingIn;

  /// Set while signed in (this app session; tokens are not persisted).
  final SpotifyProfile? profile;

  /// The last failure, cleared by the next attempt.
  final SpotifyConnectError? error;

  bool get connected => profile != null;

  SpotifyConnectState copyWith({
    bool? signingIn,
    SpotifyProfile? Function()? profile,
    SpotifyConnectError? Function()? error,
  }) => SpotifyConnectState(
    signingIn: signingIn ?? this.signingIn,
    profile: profile == null ? this.profile : profile(),
    error: error == null ? this.error : error(),
  );
}

class SpotifyConnectNotifier extends Notifier<SpotifyConnectState> {
  StreamSubscription<Uri>? _sub;
  Timer? _resumeTimer;
  bool _exchanging = false;

  @override
  SpotifyConnectState build() {
    final links = ref.watch(deepLinkSourceProvider);
    _sub = links.links.listen(handleRedirect);
    ref.onDispose(() {
      _sub?.cancel();
      _resumeTimer?.cancel();
    });
    // A redirect that arrived while Dart was not running yet.
    scheduleMicrotask(() async {
      final initial = await links.takeInitialLink();
      if (initial != null && ref.mounted) await handleRedirect(initial);
    });
    _restoreProfile();
    return const SpotifyConnectState();
  }

  Future<void> _restoreProfile() async {
    final client = ref.read(spotifyClientProvider);
    if (client == null || !await client.isSignedIn) return;
    try {
      final me = await client.me();
      if (ref.mounted) state = state.copyWith(profile: () => me);
    } catch (_) {
      // Stays signed-out looking; the next action surfaces any error.
    }
  }

  /// Saves [clientId] and opens Spotify's authorize page in the browser.
  Future<void> signIn(String clientId) async {
    final id = clientId.trim();
    if (id.isEmpty || state.signingIn) return;
    state = state.copyWith(signingIn: true, error: () => null);
    await ref.read(spotifyClientIdProvider.notifier).set(id);
    if (!ref.mounted) return;

    final auth = ref.read(spotifyAuthProvider);
    final pkce = Pkce.generate();
    final csrf = Pkce.generateState();
    await ref
        .read(spotifyPrefsStoreProvider)
        .writePending(
          PendingSpotifyAuth(
            clientId: id,
            verifier: pkce.verifier,
            state: csrf,
            createdAt: DateTime.now(),
          ),
        );
    final opened = await ref.read(externalUrlLauncherProvider)(
      auth.authorizeUrl(pkce: pkce, state: csrf),
    );
    if (!ref.mounted) return;
    if (!opened) {
      await ref.read(spotifyPrefsStoreProvider).clearPending();
      if (ref.mounted) {
        state = state.copyWith(
          signingIn: false,
          error: () => SpotifyConnectError.browser,
        );
      }
    }
  }

  static bool _isSpotifyRedirect(Uri uri) {
    final expected = Uri.parse(ClientConfig.spotifyRedirectUri);
    return uri.scheme == expected.scheme &&
        uri.host == expected.host &&
        uri.path == expected.path;
  }

  /// Completes the sign-in from the browser redirect.
  Future<void> handleRedirect(Uri uri) async {
    if (!_isSpotifyRedirect(uri) || _exchanging) return;
    _exchanging = true;
    _resumeTimer?.cancel();
    final prefs = ref.read(spotifyPrefsStoreProvider);
    try {
      final pending = await prefs.readPending();
      if (pending == null || pending.state != uri.queryParameters['state']) {
        // Not our attempt (or already used): ignore silently unless we were
        // actually waiting for one.
        if (ref.mounted && state.signingIn) {
          state = state.copyWith(
            signingIn: false,
            error: () => SpotifyConnectError.expired,
          );
        }
        return;
      }
      await prefs.clearPending();
      if (!ref.mounted) return;
      state = state.copyWith(signingIn: true, error: () => null);
      if (pending.isExpired()) {
        state = state.copyWith(
          signingIn: false,
          error: () => SpotifyConnectError.expired,
        );
        return;
      }
      if (uri.queryParameters['error'] != null) {
        state = state.copyWith(
          signingIn: false,
          error: () => SpotifyConnectError.denied,
        );
        return;
      }
      // After a cold start the stored ID may not be loaded yet.
      if (ref.read(spotifyClientIdProvider) != pending.clientId) {
        await ref.read(spotifyClientIdProvider.notifier).set(pending.clientId);
        if (!ref.mounted) return;
      }
      final client = ref.read(spotifyClientProvider);
      if (client == null) throw SpotifyAuthException('no client');
      await client.completeSignIn(
        redirect: uri,
        pkce: PkcePair(pending.verifier, Pkce.challengeFor(pending.verifier)),
        state: pending.state,
      );
      final me = await client.me();
      if (!ref.mounted) return;
      ref.invalidate(spotifyAvailableProvider);
      state = SpotifyConnectState(profile: me);
    } catch (e) {
      debugPrint('spotify: sign-in failed: $e');
      if (ref.mounted) {
        state = state.copyWith(
          signingIn: false,
          error: () => SpotifyConnectError.failed,
        );
      }
    } finally {
      _exchanging = false;
    }
  }

  /// The app came back to the foreground. When the user closed the browser
  /// without finishing, no redirect follows: stop the spinner after a short
  /// grace period (the attempt stays valid if the redirect is just late).
  void onAppResumed() {
    if (!state.signingIn || _exchanging) return;
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(milliseconds: 1500), () {
      if (ref.mounted && state.signingIn && !_exchanging) {
        state = state.copyWith(signingIn: false);
      }
    });
  }

  Future<void> disconnect() async {
    _resumeTimer?.cancel();
    await ref.read(spotifyClientProvider)?.signOut();
    await ref.read(spotifyPrefsStoreProvider).clearPending();
    if (!ref.mounted) return;
    ref.invalidate(spotifyAvailableProvider);
    state = const SpotifyConnectState();
  }

  void clearError() {
    if (state.error != null) state = state.copyWith(error: () => null);
  }
}

final spotifyConnectProvider =
    NotifierProvider<SpotifyConnectNotifier, SpotifyConnectState>(
      SpotifyConnectNotifier.new,
    );
