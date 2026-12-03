import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/providers/navigation_provider.dart';
import 'package:nova_player/features/client/config/client_gate.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

/// 1.1.0: the Client is hidden from users. Nothing of it is visible or
/// reachable; the code stays behind kClientEnabled = false.
void main() {
  test('the gate is off', () {
    expect(kClientEnabled, isFalse);
  });

  test('no Client tab in any bar order', () {
    expect(
      visibleOfflineTabs(kDefaultOfflineTabOrder),
      isNot(contains(OfflineTab.client)),
    );
    for (final order in [
      ['client', 'home', 'replay', 'library'],
      ['home', 'client', 'library', 'replay'],
    ]) {
      final a = NavAppearance.fromJson({'offlineTabOrder': order});
      // Saved orders with Client are migrated: Client parked at the end,
      // the other tabs keep the user's order.
      expect(a.offlineTabOrder.last, OfflineTab.client);
      expect(visibleOfflineTabs(a.offlineTabOrder), [
        for (final n in order)
          if (n != 'client') OfflineTab.values.byName(n),
      ]);
    }
  });

  test('Client cannot be navigated to', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(appNavigationProvider.notifier).setItem(NavItem.client);
    expect(c.read(appNavigationProvider).activeItem, isNot(NavItem.client));
  });

  test('the Top-of-the-week star (Client network) is off', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(starsConfigProvider), isNull);
    expect(c.read(starsRepositoryProvider), isNull);
    expect(c.read(starsEnabledProvider), isFalse);
  });

  test('the Spotify sign-in deep link is disabled', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final i = manifest.indexOf('SpotifyAuthCallbackActivity');
    expect(i, greaterThan(0));
    final activity = manifest.substring(i, manifest.indexOf('</activity>', i));
    expect(activity, contains('android:enabled="false"'));
  });

  test('outside the Client code, every Client entry point is gated', () {
    // Client screens/widgets may only be named in files that check the gate.
    final entry = RegExp(
      r'\b(ClientHomeTab|HomeClientCard|SpotifyConnect(Page|Screen)|'
      r'ClientSettingsSection|TopWeekTile|SpotifyConnectTile|'
      r'spotifyConnectProvider|NavItem\.client)\b',
    );
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final p = f.path.replaceAll('\\', '/');
      if (p.startsWith('lib/features/client/') ||
          p.startsWith('lib/features/stars/') ||
          p.startsWith('lib/l10n/')) {
        continue;
      }
      final src = f.readAsStringSync();
      final lines = src.split('\n');
      final usesEntry = lines.any(
        (l) => !l.trimLeft().startsWith('import ') && entry.hasMatch(l),
      );
      if (usesEntry &&
          !src.contains('kClientEnabled') &&
          !p.endsWith('client_settings_tiles.dart') &&
          // Maps the (hidden) Client bar slot to NavItem.client, which
          // setItem refuses while gated (tested above).
          !p.endsWith('nav_appearance_provider.dart')) {
        offenders.add(p);
      }
    }
    expect(offenders, isEmpty);
  });
}
