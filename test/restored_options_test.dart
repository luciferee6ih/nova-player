// 1.4 restored options: settings round-trip, the bar a 1.2/1.3 user picked,
// and the Settings tiles that switch the player look and the mini player.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/features/settings/domain/app_defaults.dart';
import 'package:nova_player/features/settings/presentation/widgets/tiles/theme/theme_settings_tiles.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/player/expanded/styled_player_layout.dart';

class _MemoryFeatures extends NovaFeatureSettingsNotifier {
  @override
  NovaFeatureSettings build() => const NovaFeatureSettings();
  @override
  Future<void> setGlassMiniPlayer(bool value) async =>
      state = state.copyWith(glassMiniPlayer: value);
  @override
  Future<void> setPlayerDesign(PlayerDesign design) async =>
      state = state.copyWith(playerDesign: design);
}

Widget _app(Widget child) => ProviderScope(
  overrides: [novaFeatureSettingsProvider.overrideWith(_MemoryFeatures.new)],
  child: MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: ListView(children: [child])),
  ),
);

void main() {
  test('defaults: glass look, glass mini player, Immersive style', () {
    const s = NovaFeatureSettings();
    expect(s.playerDesign, PlayerDesign.v2);
    expect(s.glassMiniPlayer, isTrue);
    expect(s.navbarStyle, NavbarStyle.liquid);
    expect(
      PlayerLayoutStyle.fromSetting(AppDefaults.playerStyle),
      PlayerLayoutStyle.immersive,
    );
  });

  test('glass mini player and player look survive a save', () {
    const s = NovaFeatureSettings(
      glassMiniPlayer: false,
      playerDesign: PlayerDesign.classic,
    );
    final back = NovaFeatureSettings.fromJson(s.toJson());
    expect(back, s);
    expect(back.glassMiniPlayer, isFalse);
    expect(back.playerDesign, PlayerDesign.classic);
  });

  test('a bar picked on 1.2/1.3 is kept; the old default pill moves on', () {
    NavbarStyle from(String? v2) =>
        NovaFeatureSettings.fromJson({'navbarStyleV2': v2}).navbarStyle;
    expect(from('floatingGlass'), NavbarStyle.floatingGlass);
    expect(from('classic'), NavbarStyle.classic);
    expect(from('pill'), NavbarStyle.liquid);
    expect(from(null), NavbarStyle.liquid);
    // A 1.4 choice wins over the old key.
    expect(
      NovaFeatureSettings.fromJson({
        'navbarStyleV2': 'classic',
        'navbarStyleV3': 'pill',
      }).navbarStyle,
      NavbarStyle.pill,
    );
  });

  testWidgets('Liquid Glass mini player tile switches the setting', (t) async {
    await t.pumpWidget(_app(const GlassMiniPlayerTile()));
    final container = ProviderScope.containerOf(
      t.element(find.byType(GlassMiniPlayerTile)),
    );
    expect(container.read(novaFeatureSettingsProvider).glassMiniPlayer, true);
    await t.tap(find.byKey(const ValueKey('settings_glass_mini_player')));
    await t.pump();
    expect(container.read(novaFeatureSettingsProvider).glassMiniPlayer, false);
  });

  testWidgets('Player look tile offers Liquid Glass and Classic', (t) async {
    await t.pumpWidget(_app(const PlayerDesignTile()));
    final container = ProviderScope.containerOf(
      t.element(find.byType(PlayerDesignTile)),
    );
    expect(find.text('Player look'), findsOneWidget);
    expect(find.text('Liquid Glass'), findsOneWidget);
    await t.tap(find.text('Classic'));
    await t.pump();
    expect(
      container.read(novaFeatureSettingsProvider).playerDesign,
      PlayerDesign.classic,
    );
  });
}
