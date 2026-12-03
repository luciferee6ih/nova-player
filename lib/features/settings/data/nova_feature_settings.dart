import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/services/device_performance.dart';
import 'package:nova_player/core/services/storage/local_json_store.dart';

/// How the classic Now Playing background is drawn.
enum PlayerBackgroundStyle {
  /// Blurred artwork, the player gradient or the surface, as set by the
  /// other background options.
  standard,

  /// A liquid-glass surface tinted from the artwork with ripples that pulse
  /// on the beat.
  beatGlass;

  static PlayerBackgroundStyle fromName(Object? name) =>
      PlayerBackgroundStyle.values.firstWhere(
        (s) => s.name == name,
        orElse: () => PlayerBackgroundStyle.standard,
      );
}

/// The bottom navigation bar on phones.
enum NavbarStyle {
  /// NOVA 1.4 default: the iOS 26 style floating Liquid Glass tab bar that
  /// shrinks on scroll (drawn solid when glass is off or effects reduced).
  liquid,

  /// NOVA v2: a solid dark pill (BitChord style) with a green
  /// selected tab and a round Search button. Costs no blur at all.
  pill,

  /// A floating liquid-glass pill with a separate round Search button.
  floatingGlass,

  /// The original sectioned bar.
  classic;

  static NavbarStyle fromName(Object? name) => NavbarStyle.values.firstWhere(
    (s) => s.name == name,
    orElse: () => NavbarStyle.liquid,
  );
}

/// How Liquid Glass is drawn (Settings > Appearance > Glass).
enum GlassMode {
  /// Refraction lens on capable phones, lighter blur on slower ones, solid
  /// when the user turned Reduce effects on.
  auto,

  /// Always the refraction lens (falls back to blur where unsupported).
  lens,

  /// Frosted blur only.
  blur,

  /// No see-through glass at all.
  solid;

  static GlassMode fromName(Object? name) => GlassMode.values.firstWhere(
    (s) => s.name == name,
    orElse: () => GlassMode.auto,
  );
}

/// The portrait Now Playing screen.
enum PlayerDesign {
  /// NOVA v2: large artwork, title/artist, weekly star, seek bar and the
  /// full transport row (BitChord style).
  v2,

  /// The v1 player and its styles (Settings > Now Playing > Player Style).
  classic;

  static PlayerDesign fromName(Object? name) => PlayerDesign.values.firstWhere(
    (s) => s.name == name,
    orElse: () => PlayerDesign.v2,
  );
}

/// Settings of the newer optional features (Beat Glass, Reduce effects,
/// Harmonic Queue, the v2 navigation bar and player). Kept in
/// [LocalJsonStore] like the crossfade settings, so they never need an Isar
/// schema migration. The optional effects are off by default; the v2 pill
/// bar and v2 player are the defaults.
class NovaFeatureSettings {
  const NovaFeatureSettings({
    this.playerBackgroundStyle = PlayerBackgroundStyle.standard,
    this.reduceEffects,
    this.harmonicQueue = false,
    this.navbarStyle = NavbarStyle.liquid,
    this.playerDesign = PlayerDesign.v2,
    this.glassMode = GlassMode.auto,
    this.glassMiniPlayer = true,
  });

  /// The mini player as a Liquid Glass capsule (1.4 default). Off: the
  /// v1.3 bar, frosted only when "Frosted music bar" is on (or with the
  /// dynamic theme's blur).
  final bool glassMiniPlayer;

  /// How glass surfaces are drawn.
  final GlassMode glassMode;

  /// The style the user picked. Read [effectiveNavbarStyle] to draw it.
  final NavbarStyle navbarStyle;

  final PlayerDesign playerDesign;

  /// Glass is never drawn while effects are reduced (slower phones): the
  /// solid pill takes its place.
  NavbarStyle get effectiveNavbarStyle =>
      navbarStyle == NavbarStyle.floatingGlass && reduceEffectsActive
      ? NavbarStyle.pill
      : navbarStyle;

  final PlayerBackgroundStyle playerBackgroundStyle;

  /// The user's "Reduce effects on slower phones" choice. Null = never
  /// touched: follows [DevicePerformance.isLowEnd].
  final bool? reduceEffects;

  /// Reorder the upcoming queue by key and tempo compatibility.
  final bool harmonicQueue;

  bool get beatGlass =>
      playerBackgroundStyle == PlayerBackgroundStyle.beatGlass;

  /// Whether effects run in their cheap, still form right now.
  bool get reduceEffectsActive => reduceEffects ?? DevicePerformance.isLowEnd;

  NovaFeatureSettings copyWith({
    PlayerBackgroundStyle? playerBackgroundStyle,
    Object? reduceEffects = _keep,
    bool? harmonicQueue,
    NavbarStyle? navbarStyle,
    PlayerDesign? playerDesign,
    GlassMode? glassMode,
    bool? glassMiniPlayer,
  }) => NovaFeatureSettings(
    playerBackgroundStyle: playerBackgroundStyle ?? this.playerBackgroundStyle,
    reduceEffects: identical(reduceEffects, _keep)
        ? this.reduceEffects
        : reduceEffects as bool?,
    harmonicQueue: harmonicQueue ?? this.harmonicQueue,
    navbarStyle: navbarStyle ?? this.navbarStyle,
    playerDesign: playerDesign ?? this.playerDesign,
    glassMode: glassMode ?? this.glassMode,
    glassMiniPlayer: glassMiniPlayer ?? this.glassMiniPlayer,
  );

  Map<String, dynamic> toJson() => {
    'playerBackgroundStyle': playerBackgroundStyle.name,
    'reduceEffects': reduceEffects,
    'harmonicQueue': harmonicQueue,
    // A new key each redesign: v1 stored 'navbarStyle', v2 'navbarStyleV2'
    // (pill); 1.4 starts everyone on the Liquid Glass tab bar.
    'navbarStyleV3': navbarStyle.name,
    'playerDesign': playerDesign.name,
    'glassMode': glassMode.name,
    'glassMiniPlayer': glassMiniPlayer,
  };

  factory NovaFeatureSettings.fromJson(Map<String, dynamic> json) =>
      NovaFeatureSettings(
        playerBackgroundStyle: PlayerBackgroundStyle.fromName(
          json['playerBackgroundStyle'],
        ),
        reduceEffects: json['reduceEffects'] as bool?,
        harmonicQueue: json['harmonicQueue'] as bool? ?? false,
        // A bar the user picked on 1.2/1.3 other than that version's
        // default pill is kept; the pill moves to the Liquid Glass bar.
        navbarStyle: json['navbarStyleV3'] != null
            ? NavbarStyle.fromName(json['navbarStyleV3'])
            : switch (json['navbarStyleV2']) {
                'floatingGlass' => NavbarStyle.floatingGlass,
                'classic' => NavbarStyle.classic,
                _ => NavbarStyle.liquid,
              },
        playerDesign: PlayerDesign.fromName(json['playerDesign']),
        glassMode: GlassMode.fromName(json['glassMode']),
        glassMiniPlayer: json['glassMiniPlayer'] as bool? ?? true,
      );

  @override
  bool operator ==(Object other) =>
      other is NovaFeatureSettings &&
      other.playerBackgroundStyle == playerBackgroundStyle &&
      other.reduceEffects == reduceEffects &&
      other.harmonicQueue == harmonicQueue &&
      other.navbarStyle == navbarStyle &&
      other.playerDesign == playerDesign &&
      other.glassMode == glassMode &&
      other.glassMiniPlayer == glassMiniPlayer;

  @override
  int get hashCode => Object.hash(
    playerBackgroundStyle,
    reduceEffects,
    harmonicQueue,
    navbarStyle,
    playerDesign,
    glassMode,
    glassMiniPlayer,
  );
}

const Object _keep = Object();

class NovaFeatureSettingsNotifier extends Notifier<NovaFeatureSettings> {
  static const storeKey = 'nova_feature_settings_v1';

  @override
  NovaFeatureSettings build() {
    final cached = LocalJsonStore.readSync(storeKey);
    if (cached is Map) {
      return NovaFeatureSettings.fromJson(Map<String, dynamic>.from(cached));
    }
    _load();
    return const NovaFeatureSettings();
  }

  Future<void> _load() async {
    final raw = await LocalJsonStore.read(storeKey);
    if (raw is Map) {
      state = NovaFeatureSettings.fromJson(Map<String, dynamic>.from(raw));
    }
  }

  Future<void> _update(
    NovaFeatureSettings Function(NovaFeatureSettings) transform,
  ) async {
    final next = transform(state);
    if (next == state) return;
    state = next;
    await LocalJsonStore.write(storeKey, next.toJson());
  }

  Future<void> setPlayerBackgroundStyle(PlayerBackgroundStyle style) =>
      _update((s) => s.copyWith(playerBackgroundStyle: style));

  Future<void> setReduceEffects(bool value) =>
      _update((s) => s.copyWith(reduceEffects: value));

  Future<void> setNavbarStyle(NavbarStyle style) =>
      _update((s) => s.copyWith(navbarStyle: style));

  Future<void> setPlayerDesign(PlayerDesign design) =>
      _update((s) => s.copyWith(playerDesign: design));

  Future<void> setGlassMode(GlassMode mode) =>
      _update((s) => s.copyWith(glassMode: mode));

  Future<void> setGlassMiniPlayer(bool value) =>
      _update((s) => s.copyWith(glassMiniPlayer: value));

  Future<void> setHarmonicQueue(bool value) =>
      _update((s) => s.copyWith(harmonicQueue: value));
}

final novaFeatureSettingsProvider =
    NotifierProvider<NovaFeatureSettingsNotifier, NovaFeatureSettings>(
      NovaFeatureSettingsNotifier.new,
    );
