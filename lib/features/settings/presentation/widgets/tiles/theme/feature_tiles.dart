part of 'theme_settings_tiles.dart';

/// A row of choice chips under a title, like the lyric line transition.
class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.options,
    required this.current,
    required this.onSelected,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<(T, String)> options;
  final T current;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title, style: _tileTitleStyle()),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle, style: _tileSubtitleStyle()),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in options)
                  ChoiceChip(
                    // The label's colour and weight ease with the chip's
                    // own selection fill (they used to snap).
                    label: AnimatedDefaultTextStyle(
                      duration: NovaMotion.quick,
                      curve: NovaMotion.standard,
                      style: DefaultTextStyle.of(context).style.copyWith(
                        color: current == value
                            ? kNovaGreen
                            : Theme.of(context).colorScheme.onSurface,
                        fontWeight: current == value
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      child: Text(label),
                    ),
                    selected: current == value,
                    showCheckmark: false,
                    // v2: the selected option is green, not white.
                    selectedColor: kNovaGreen.withValues(alpha: 0.16),
                    side: current == value
                        ? const BorderSide(color: kNovaGreen)
                        : null,
                    onSelected: (_) {
                      if (current == value) return;
                      AppHaptics.selection();
                      onSelected(value);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Appearance > Navigation bar style: the v2 pill (default), floating
/// glass or classic. Glass is forced off while effects are reduced.
class NavbarStyleTile extends ConsumerWidget {
  const NavbarStyleTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final (current, reduced) = ref.watch(
      novaFeatureSettingsProvider.select(
        (s) => (s.navbarStyle, s.reduceEffectsActive),
      ),
    );
    final glassBlocked = current == NavbarStyle.floatingGlass && reduced;
    return _ChoiceTile<NavbarStyle>(
      icon: LucideIcons.panelBottom,
      title: l10n.navbarStyle,
      subtitle: glassBlocked
          ? '${l10n.navbarStyleV2Desc}\n${l10n.navbarGlassReduced}'
          : l10n.navbarStyleV2Desc,
      current: current,
      options: [
        (NavbarStyle.liquid, l10n.navbarLiquid),
        (NavbarStyle.pill, l10n.navbarPill),
        (NavbarStyle.floatingGlass, l10n.navbarFloatingGlass),
        (NavbarStyle.classic, l10n.navbarClassic),
      ],
      onSelected: (v) =>
          ref.read(novaFeatureSettingsProvider.notifier).setNavbarStyle(v),
    );
  }
}

/// Appearance > Theme: System (follows the phone, default), Light or Dark.
class ThemeModeTile extends ConsumerWidget {
  const ThemeModeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.themeMode),
    );
    return KeyedSubtree(
      key: const ValueKey('settings_theme_mode'),
      child: _ChoiceTile<AppThemeMode>(
        icon: LucideIcons.sunMoon,
        title: l10n.settingsTheme,
        subtitle: l10n.settingsThemeDesc,
        current: current,
        options: [
          (AppThemeMode.system, l10n.themeSystem),
          (AppThemeMode.light, l10n.themeLight),
          (AppThemeMode.dark, l10n.themeDark),
        ],
        onSelected: (v) =>
            ref.read(novaFeatureSettingsProvider.notifier).setThemeMode(v),
      ),
    );
  }
}

/// Appearance > Liquid Glass: Auto (lens on capable phones, lighter blur
/// on slower ones), Lens, Frosted or Solid.
class GlassModeTile extends ConsumerWidget {
  const GlassModeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.glassMode),
    );
    return KeyedSubtree(
      key: const ValueKey('settings_glass_mode'),
      child: _ChoiceTile<GlassMode>(
        icon: LucideIcons.gem,
        title: l10n.glassMode,
        subtitle: l10n.glassModeDesc,
        current: current,
        options: [
          (GlassMode.auto, l10n.glassModeAuto),
          (GlassMode.lens, l10n.glassModeLens),
          (GlassMode.blur, l10n.glassModeBlur),
          (GlassMode.solid, l10n.glassModeSolid),
        ],
        onSelected: (v) =>
            ref.read(novaFeatureSettingsProvider.notifier).setGlassMode(v),
      ),
    );
  }
}

/// Appearance > Customise bars: opens the bar customiser (glass, labels,
/// blur, tint, corners, tab order) for the bar.
class NavCustomizeTile extends ConsumerWidget {
  const NavCustomizeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      key: const ValueKey('settings_customize_bars'),
      leading: const Icon(LucideIcons.slidersHorizontal),
      title: Text(l10n.settingsCustomizeBars, style: _tileTitleStyle()),
      subtitle: Text(
        l10n.settingsCustomizeBarsDesc,
        style: _tileSubtitleStyle(),
      ),
      trailing: Icon(
        LucideIcons.chevronRightDir,
        color: NovaInk.fg38,
        size: 20,
      ),
      onTap: () {
        AppHaptics.light();
        showNavCustomizerSheet(context);
      },
    );
  }
}

/// Appearance > Glass bars: the bar as see-through glass (one backdrop
/// blur). While Reduce effects is
/// on (by itself on slower phones) the bars stay solid and the tile says so.
class GlassBarsTile extends ConsumerWidget {
  const GlassBarsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final glass = ref.watch(
      navAppearanceProvider.select((a) => a.glassEnabled),
    );
    final reduced = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    return SwitchListTile(
      key: const ValueKey('settings_glass_bars'),
      secondary: const Icon(LucideIcons.panelBottomDashed),
      title: Text(l10n.settingsGlassBars, style: _tileTitleStyle()),
      subtitle: Text(
        glass && reduced
            ? '${l10n.settingsGlassBarsDesc}\n${l10n.navbarGlassReduced}'
            : l10n.settingsGlassBarsDesc,
        style: _tileSubtitleStyle(),
      ),
      value: glass,
      onChanged: (v) {
        AppHaptics.selection();
        final notifier = ref.read(navAppearanceProvider.notifier);
        notifier.set(ref.read(navAppearanceProvider).copyWith(glassEnabled: v));
        notifier.flush();
      },
    );
  }
}

/// Note at the top of the classic-player options while the v2 player is
/// chosen: they keep their values and apply once Classic is picked again.
class ClassicPlayerNoteTile extends StatelessWidget {
  const ClassicPlayerNoteTile({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      key: const ValueKey('settings_classic_player_note'),
      leading: Icon(LucideIcons.info, color: NovaInk.fg54),
      title: Text(l10n.settingsClassicPlayerNote, style: _tileSubtitleStyle()),
    );
  }
}

/// The bar customiser as a bottom sheet, bound to the saved appearance.
Future<void> showNavCustomizerSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: kPillSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      builder: (context) => const NavCustomizerHost(),
    );

/// Feeds [NavCustomizerSheet] from [navAppearanceProvider] and saves every
/// change (written to disk when it settles, and when the sheet closes).
class NavCustomizerHost extends ConsumerStatefulWidget {
  const NavCustomizerHost({super.key});

  @override
  ConsumerState<NavCustomizerHost> createState() => _NavCustomizerHostState();
}

class _NavCustomizerHostState extends ConsumerState<NavCustomizerHost> {
  late final NavAppearanceNotifier _notifier = ref.read(
    navAppearanceProvider.notifier,
  );

  @override
  void dispose() {
    _notifier.flush();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(navAppearanceProvider);
    final reduced = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    return NavCustomizerSheet(
      value: value,
      glassBlocked: reduced,
      onChanged: _notifier.set,
    );
  }
}

/// Appearance / Now Playing > Player style: the v2 (BitChord-style) player
/// or the classic v1 player with its own styles.
class PlayerDesignTile extends ConsumerWidget {
  const PlayerDesignTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.playerDesign),
    );
    return _ChoiceTile<PlayerDesign>(
      icon: LucideIcons.disc3,
      title: l10n.playerLook,
      subtitle: l10n.playerLookDesc,
      current: current,
      options: [
        (PlayerDesign.v2, l10n.settingsPlayerStyleBitChord),
        (PlayerDesign.classic, l10n.settingsPlayerStyleClassic),
      ],
      onSelected: (v) =>
          ref.read(novaFeatureSettingsProvider.notifier).setPlayerDesign(v),
    );
  }
}

/// Display > Liquid Glass mini player: the glass capsule (default) or the
/// v1.3 bar, which follows "Frosted music bar" again.
class GlassMiniPlayerTile extends ConsumerWidget {
  const GlassMiniPlayerTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final value = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.glassMiniPlayer),
    );
    return SwitchListTile(
      key: const ValueKey('settings_glass_mini_player'),
      secondary: const Icon(LucideIcons.gem),
      title: Text(l10n.glassMiniPlayer, style: _tileTitleStyle()),
      subtitle: Text(l10n.glassMiniPlayerDesc, style: _tileSubtitleStyle()),
      value: value,
      onChanged: (v) {
        AppHaptics.selection();
        ref.read(novaFeatureSettingsProvider.notifier).setGlassMiniPlayer(v);
      },
    );
  }
}

/// Reduce effects on slower phones: still, unblurred glass. Starts on by
/// itself on a phone [DevicePerformance] counts as slower.
class ReduceEffectsTile extends ConsumerWidget {
  const ReduceEffectsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final value = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    return SwitchListTile(
      secondary: const Icon(LucideIcons.gauge),
      title: Text(l10n.reduceEffects, style: _tileTitleStyle()),
      subtitle: Text(l10n.reduceEffectsDesc, style: _tileSubtitleStyle()),
      value: value,
      onChanged: (v) {
        AppHaptics.selection();
        ref.read(novaFeatureSettingsProvider.notifier).setReduceEffects(v);
      },
    );
  }
}

/// Now Playing > Player background > Background style: Standard or Beat
/// Glass (off by default).
class PlayerBackgroundStyleTile extends ConsumerWidget {
  const PlayerBackgroundStyleTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.playerBackgroundStyle),
    );
    return _ChoiceTile<PlayerBackgroundStyle>(
      icon: LucideIcons.droplets,
      title: l10n.playerBackgroundStyle,
      subtitle: l10n.playerBackgroundStyleDesc,
      current: current,
      options: [
        (PlayerBackgroundStyle.standard, l10n.playerBackgroundStandard),
        (PlayerBackgroundStyle.beatGlass, l10n.playerBackgroundBeatGlass),
      ],
      onSelected: (v) => ref
          .read(novaFeatureSettingsProvider.notifier)
          .setPlayerBackgroundStyle(v),
    );
  }
}

/// Appearance > App icon: Black (default), White or Colorful launcher icon.
class AppIconTile extends StatefulWidget {
  const AppIconTile({super.key});

  @override
  State<AppIconTile> createState() => _AppIconTileState();
}

class _AppIconTileState extends State<AppIconTile> {
  AppIconChoice _current = AppIconChoice.black;

  @override
  void initState() {
    super.initState();
    AppIconService.current().then((c) {
      if (mounted) setState(() => _current = c);
    });
  }

  Future<void> _select(AppIconChoice choice) async {
    final previous = _current;
    setState(() => _current = choice);
    final ok = await AppIconService.set(choice);
    if (!ok && mounted) setState(() => _current = previous);
  }

  @override
  Widget build(BuildContext context) {
    if (!AppIconService.isSupported) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return _ChoiceTile<AppIconChoice>(
      icon: LucideIcons.appWindow,
      title: l10n.appIcon,
      subtitle: l10n.appIconDesc,
      current: _current,
      options: [
        (AppIconChoice.black, l10n.appIconBlack),
        (AppIconChoice.white, l10n.appIconWhite),
        (AppIconChoice.aurora, l10n.appIconAurora),
      ],
      onSelected: _select,
    );
  }
}

/// A NovaFeatureSettings on/off row (1.1.0 options).
class _FeatureSwitchTile extends ConsumerWidget {
  const _FeatureSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.read,
    required this.write,
  });

  final IconData icon;
  final String Function(AppLocalizations) title;
  final String Function(AppLocalizations) subtitle;
  final bool Function(NovaFeatureSettings) read;
  final Future<void> Function(NovaFeatureSettingsNotifier, bool) write;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final value = ref.watch(novaFeatureSettingsProvider.select(read));
    return SwitchListTile(
      secondary: Icon(icon),
      title: Text(title(l10n), style: _tileTitleStyle()),
      subtitle: Text(subtitle(l10n), style: _tileSubtitleStyle()),
      value: value,
      onChanged: (v) {
        AppHaptics.selection();
        write(ref.read(novaFeatureSettingsProvider.notifier), v);
      },
    );
  }
}

/// Now Playing > Immersive: tint the player from the cover.
class ImmersiveCoverTintTile extends StatelessWidget {
  const ImmersiveCoverTintTile({super.key});

  @override
  Widget build(BuildContext context) => _FeatureSwitchTile(
    key: const ValueKey('settings_immersive_cover_tint'),
    icon: LucideIcons.palette,
    title: (l) => l.immersiveCoverTint,
    subtitle: (l) => l.immersiveCoverTintDesc,
    read: (s) => s.immersiveCoverTint,
    write: (n, v) => n.setImmersiveCoverTint(v),
  );
}

/// Now Playing > Immersive: the synced lyric line under the cover.
class ImmersiveLyricLineTile extends StatelessWidget {
  const ImmersiveLyricLineTile({super.key});

  @override
  Widget build(BuildContext context) => _FeatureSwitchTile(
    key: const ValueKey('settings_immersive_lyric_line'),
    icon: LucideIcons.micVocal,
    title: (l) => l.immersiveLyricLine,
    subtitle: (l) => l.immersiveLyricLineDesc,
    read: (s) => s.immersiveLyricLine,
    write: (n, v) => n.setImmersiveLyricLine(v),
  );
}

/// Appearance: buttons, tab bar and mini player follow the cover.
class AppCoverTintTile extends StatelessWidget {
  const AppCoverTintTile({super.key});

  @override
  Widget build(BuildContext context) => _FeatureSwitchTile(
    key: const ValueKey('settings_app_cover_tint'),
    icon: LucideIcons.paintbrush,
    title: (l) => l.appCoverTint,
    subtitle: (l) => l.appCoverTintDesc,
    read: (s) => s.appCoverTint,
    write: (n, v) => n.setAppCoverTint(v),
  );
}

/// Appearance > Liquid glass (1.1.2, off by default): the bottom cluster
/// refracts what is behind it. Says when this phone can't draw it, and
/// suggests leaving it off on slower phones.
class LiquidGlassTile extends ConsumerWidget {
  const LiquidGlassTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bool value = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.liquidGlassBar),
    );
    final bool slow = ref.watch(deviceLowEndProvider);
    final String subtitle = !glassShaderFiltersSupported
        ? '${l10n.liquidGlassBarDesc}. ${l10n.liquidGlassBarUnsupported}'
        : slow
        ? '${l10n.liquidGlassBarDesc}. ${l10n.liquidGlassBarSlow}'
        : l10n.liquidGlassBarDesc;
    return SwitchListTile(
      key: const ValueKey('settings_liquid_glass'),
      secondary: const Icon(LucideIcons.aperture),
      title: Text(l10n.liquidGlassBar, style: _tileTitleStyle()),
      subtitle: Text(subtitle, style: _tileSubtitleStyle()),
      value: value,
      onChanged: (v) {
        AppHaptics.selection();
        ref.read(novaFeatureSettingsProvider.notifier).setLiquidGlassBar(v);
      },
    );
  }
}

/// Appearance > Swipe the mini player to skip (1.1.2, off by default).
class MiniSwipeSkipTile extends StatelessWidget {
  const MiniSwipeSkipTile({super.key});

  @override
  Widget build(BuildContext context) => _FeatureSwitchTile(
    key: const ValueKey('settings_mini_swipe_skip'),
    icon: LucideIcons.arrowLeftRight,
    title: (l) => l.miniSwipeSkip,
    subtitle: (l) => l.miniSwipeSkipDesc,
    read: (s) => s.miniSwipeSkip,
    write: (n, v) => n.setMiniSwipeSkip(v),
  );
}

/// Appearance > Cover glow under the mini player (1.1.2, off by default).
class MiniCoverGlowTile extends StatelessWidget {
  const MiniCoverGlowTile({super.key});

  @override
  Widget build(BuildContext context) => _FeatureSwitchTile(
    key: const ValueKey('settings_mini_cover_glow'),
    icon: LucideIcons.sunMedium,
    title: (l) => l.miniCoverGlow,
    subtitle: (l) => l.miniCoverGlowDesc,
    read: (s) => s.miniCoverGlow,
    write: (n, v) => n.setMiniCoverGlow(v),
  );
}

/// Appearance > Shrink cover on pause (1.1.2, off by default).
class PauseCoverShrinkTile extends StatelessWidget {
  const PauseCoverShrinkTile({super.key});

  @override
  Widget build(BuildContext context) => _FeatureSwitchTile(
    key: const ValueKey('settings_pause_cover_shrink'),
    icon: LucideIcons.shrink,
    title: (l) => l.pauseCoverShrink,
    subtitle: (l) => l.pauseCoverShrinkDesc,
    read: (s) => s.pauseCoverShrink,
    write: (n, v) => n.setPauseCoverShrink(v),
  );
}
