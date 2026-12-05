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

/// Light or dark app theme (Settings > Appearance > Theme).
enum AppThemeMode {
  system,
  light,
  dark;

  static AppThemeMode fromName(Object? name) => AppThemeMode.values.firstWhere(
    (m) => m.name == name,
    orElse: () => AppThemeMode.system,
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
    this.themeMode = AppThemeMode.system,
    this.performanceOverlay = false,
    this.immersiveCoverTint = true,
    this.immersiveLyricLine = true,
    this.appCoverTint = false,
    this.liquidGlassBar = false,
    this.miniSwipeSkip = false,
    this.miniCoverGlow = false,
    this.pauseCoverShrink = false,
  });

  /// System / Light / Dark (1.5; default follows the phone).
  final AppThemeMode themeMode;

  /// Immersive Now Playing: tint the background, seek bar and play button
  /// from the cover (default on).
  final bool immersiveCoverTint;

  /// Immersive Now Playing: the current synced lyric line under the cover.
  final bool immersiveLyricLine;

  /// App-wide cover tint: buttons, the tab bar accent and the mini player
  /// follow the current song's palette (off by default).
  final bool appCoverTint;

  /// 1.1.2 Appearance > Liquid glass: the tab bar, Search button and mini
  /// player refract what is behind them (lens shader, cover-tinted). Off
  /// by default; suggested off on slower phones.
  final bool liquidGlassBar;

  /// 1.1.2: swipe the mini player sideways to skip (off by default).
  final bool miniSwipeSkip;

  /// 1.1.2: a soft glow in the cover's colours under the mini player
  /// (pre-blurred once per cover; off by default).
  final bool miniCoverGlow;

  /// 1.1.2: the full player's cover shrinks a little while paused.
  final bool pauseCoverShrink;

  /// Flutter's frame-time overlay (hidden developer option in About).
  final bool performanceOverlay;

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
    AppThemeMode? themeMode,
    bool? performanceOverlay,
    bool? immersiveCoverTint,
    bool? immersiveLyricLine,
    bool? appCoverTint,
    bool? liquidGlassBar,
    bool? miniSwipeSkip,
    bool? miniCoverGlow,
    bool? pauseCoverShrink,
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
    themeMode: themeMode ?? this.themeMode,
    performanceOverlay: performanceOverlay ?? this.performanceOverlay,
    immersiveCoverTint: immersiveCoverTint ?? this.immersiveCoverTint,
    immersiveLyricLine: immersiveLyricLine ?? this.immersiveLyricLine,
    appCoverTint: appCoverTint ?? this.appCoverTint,
    liquidGlassBar: liquidGlassBar ?? this.liquidGlassBar,
    miniSwipeSkip: miniSwipeSkip ?? this.miniSwipeSkip,
    miniCoverGlow: miniCoverGlow ?? this.miniCoverGlow,
    pauseCoverShrink: pauseCoverShrink ?? this.pauseCoverShrink,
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
    'themeMode': themeMode.name,
    'performanceOverlay': performanceOverlay,
    'immersiveCoverTint': immersiveCoverTint,
    'immersiveLyricLine': immersiveLyricLine,
    'appCoverTint': appCoverTint,
    'liquidGlassBar': liquidGlassBar,
    'miniSwipeSkip': miniSwipeSkip,
    'miniCoverGlow': miniCoverGlow,
    'pauseCoverShrink': pauseCoverShrink,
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
        themeMode: AppThemeMode.fromName(json['themeMode']),
        performanceOverlay: json['performanceOverlay'] as bool? ?? false,
        immersiveCoverTint: json['immersiveCoverTint'] as bool? ?? true,
        immersiveLyricLine: json['immersiveLyricLine'] as bool? ?? true,
        appCoverTint: json['appCoverTint'] as bool? ?? false,
        liquidGlassBar: json['liquidGlassBar'] as bool? ?? false,
        miniSwipeSkip: json['miniSwipeSkip'] as bool? ?? false,
        miniCoverGlow: json['miniCoverGlow'] as bool? ?? false,
        pauseCoverShrink: json['pauseCoverShrink'] as bool? ?? false,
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
      other.glassMiniPlayer == glassMiniPlayer &&
      other.themeMode == themeMode &&
      other.performanceOverlay == performanceOverlay &&
      other.immersiveCoverTint == immersiveCoverTint &&
      other.immersiveLyricLine == immersiveLyricLine &&
      other.appCoverTint == appCoverTint &&
      other.liquidGlassBar == liquidGlassBar &&
      other.miniSwipeSkip == miniSwipeSkip &&
      other.miniCoverGlow == miniCoverGlow &&
      other.pauseCoverShrink == pauseCoverShrink;

  @override
  int get hashCode => Object.hash(
    playerBackgroundStyle,
    reduceEffects,
    harmonicQueue,
    navbarStyle,
    playerDesign,
    glassMode,
    glassMiniPlayer,
    themeMode,
    performanceOverlay,
    immersiveCoverTint,
    immersiveLyricLine,
    appCoverTint,
    liquidGlassBar,
    miniSwipeSkip,
    miniCoverGlow,
    pauseCoverShrink,
  );
}

const Object _keep = Object();

class NovaFeatureSettingsNotifier extends Notifier<NovaFeatureSettings> {
  static const storeKey = 'nova_feature_settings_v1';

  @override
  NovaFeatureSettings build() {
    // When the frame check marks the phone slow after startup, everything
    // reading reduceEffectsActive must see it: publish a fresh instance.
    final perf = DevicePerformance.lowEndListenable;
    void onPerf() => state = state.copyWith();
    perf.addListener(onPerf);
    ref.onDispose(() => perf.removeListener(onPerf));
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

  Future<void> setThemeMode(AppThemeMode mode) =>
      _update((s) => s.copyWith(themeMode: mode));

  Future<void> setPerformanceOverlay(bool value) =>
      _update((s) => s.copyWith(performanceOverlay: value));

  Future<void> setImmersiveCoverTint(bool value) =>
      _update((s) => s.copyWith(immersiveCoverTint: value));

  Future<void> setImmersiveLyricLine(bool value) =>
      _update((s) => s.copyWith(immersiveLyricLine: value));

  Future<void> setAppCoverTint(bool value) =>
      _update((s) => s.copyWith(appCoverTint: value));

  Future<void> setLiquidGlassBar(bool value) =>
      _update((s) => s.copyWith(liquidGlassBar: value));

  Future<void> setMiniSwipeSkip(bool value) =>
      _update((s) => s.copyWith(miniSwipeSkip: value));

  Future<void> setMiniCoverGlow(bool value) =>
      _update((s) => s.copyWith(miniCoverGlow: value));

  Future<void> setPauseCoverShrink(bool value) =>
      _update((s) => s.copyWith(pauseCoverShrink: value));

  /// Always notifies (a new instance), so a device-class change reaches
  /// every select on reduceEffectsActive even though the stored values are
  /// equal.
  @override
  bool updateShouldNotify(
    NovaFeatureSettings previous,
    NovaFeatureSettings next,
  ) => !identical(previous, next);

  Future<void> setHarmonicQueue(bool value) =>
      _update((s) => s.copyWith(harmonicQueue: value));
}

final novaFeatureSettingsProvider =
    NotifierProvider<NovaFeatureSettingsNotifier, NovaFeatureSettings>(
      NovaFeatureSettingsNotifier.new,
    );
