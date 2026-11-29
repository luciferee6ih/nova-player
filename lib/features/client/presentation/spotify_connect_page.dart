// Hosts SpotifyConnectScreen on the real sign-in (spotify_connect_providers).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/l10n/app_localizations.dart';

import '../config/client_config.dart';
import '../providers/client_providers.dart';
import '../providers/spotify_connect_providers.dart';
import 'spotify_connect_screen.dart';

final Uri _developerDashboard = Uri.parse(
  'https://developer.spotify.com/dashboard',
);

String spotifyConnectErrorText(AppLocalizations l10n, SpotifyConnectError e) =>
    switch (e) {
      SpotifyConnectError.browser => l10n.spotifyConnectErrorBrowser,
      SpotifyConnectError.denied => l10n.spotifyConnectErrorDenied,
      SpotifyConnectError.failed => l10n.spotifyConnectErrorFailed,
      SpotifyConnectError.expired => l10n.spotifyConnectErrorExpired,
    };

class SpotifyConnectPage extends ConsumerStatefulWidget {
  const SpotifyConnectPage({super.key});

  @override
  ConsumerState<SpotifyConnectPage> createState() => _SpotifyConnectPageState();
}

class _SpotifyConnectPageState extends ConsumerState<SpotifyConnectPage> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(spotifyConnectProvider.notifier).onAppResumed(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    ref.listen(spotifyConnectProvider.select((s) => s.error), (_, error) {
      if (error == null) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(spotifyConnectErrorText(l10n, error)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      ref.read(spotifyConnectProvider.notifier).clearError();
    });
    final connect = ref.watch(spotifyConnectProvider);
    final clientId = ref.watch(spotifyClientIdProvider);
    final reduce = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    final avatar = connect.profile?.imageUrl;
    return SpotifyConnectScreen(
      initialClientId: clientId,
      connectedName: connect.profile?.displayName,
      connectedAvatar: avatar == null
          ? null
          : CachedNetworkImageProvider(avatar, maxWidth: 192, maxHeight: 192),
      signingIn: connect.signingIn,
      reduceEffects: reduce,
      onSignIn: (id) => ref.read(spotifyConnectProvider.notifier).signIn(id),
      onBack: () => Navigator.of(context).maybePop(),
      onLater: () => Navigator.of(context).maybePop(),
      onDisconnect: () =>
          ref.read(spotifyConnectProvider.notifier).disconnect(),
      onOpenDeveloperSite: () =>
          ref.read(externalUrlLauncherProvider)(_developerDashboard),
    );
  }
}

/// Sanity check used by the screen's redirect chip and the manifest: both
/// must say the same thing as ClientConfig.
bool get spotifyRedirectUriMatchesConfig =>
    kSpotifyRedirectUri == ClientConfig.spotifyRedirectUri;
