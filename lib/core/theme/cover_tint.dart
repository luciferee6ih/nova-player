import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/theme/artwork_palette.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';

/// Settings > Appearance > "Cover colours across the app" (off by
/// default): buttons, the tab bar accent and the mini player follow the
/// playing song's cover.
///
/// The colours come from [artworkPaletteProvider] (read off the UI thread,
/// cached per artwork): the app's theme takes the palette's accent once per
/// song change, nothing runs per frame. Widgets that used the fixed accent
/// read it through [CoverTint.accentOf], which then follows the theme.
abstract final class CoverTint {
  /// Set by the app root while a cover palette is applied.
  static bool active = false;

  /// [fallback] normally; the cover's accent (the theme's primary) while
  /// the tint is on.
  static Color accentOf(BuildContext context, Color fallback) =>
      active ? Theme.of(context).colorScheme.primary : fallback;

  /// The theme with the cover's [accent] as its primary colour.
  static ColorScheme apply(ColorScheme scheme, Color accent) => scheme.copyWith(
    primary: accent,
    secondary: accent,
    onPrimary: accent.computeLuminance() > 0.4
        ? const Color(0xFF111113)
        : Colors.white,
  );
}

/// The playing song's palette while the app-wide tint is on, else null. The
/// last palette stays while the next cover's is read, so the accent goes
/// straight from one song's colour to the next.
final appCoverPaletteProvider =
    NotifierProvider<AppCoverPaletteNotifier, ArtworkPalette?>(
      AppCoverPaletteNotifier.new,
    );

class AppCoverPaletteNotifier extends Notifier<ArtworkPalette?> {
  ArtworkPalette? _last;

  @override
  ArtworkPalette? build() {
    final bool on = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.appCoverTint),
    );
    if (!on) return _last = null;
    final String? art = ref.watch(
      playbackProvider.select((s) => s.currentSong?.artPath),
    );
    if (art == null || art.isEmpty) return _last = null;
    final AsyncValue<ArtworkPalette?> read = ref.watch(
      artworkPaletteProvider(art),
    );
    if (read.isLoading && !read.hasValue) return _last;
    return _last = read.value;
  }
}
