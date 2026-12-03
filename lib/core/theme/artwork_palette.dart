import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:nova_player/core/utils/artwork_colors.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

/// The Now Playing tint taken from the song's cover (1.1, brought back from
/// the earlier dynamic-palette player): a background wash and an accent for
/// the seek bar and the play button, for both the dark and the light theme.
///
/// The colours come from [ArtworkColors] (quantised on a background
/// isolate, cached per artwork), so reading them costs no UI frames; this
/// only adjusts their HCT tone so text and glyphs on top stay readable.
class ArtworkPalette {
  const ArtworkPalette({
    required this.accentDark,
    required this.accentLight,
    required this.washDark,
    required this.washLight,
  });

  /// Accent on a dark background: tone >= 62 (>= 4.5:1 on near-black).
  final Color accentDark;

  /// Accent on a light background: tone <= 40 (>= 4.5:1 on near-white).
  final Color accentLight;

  /// The background tint at the top of the player (dark: tone 22, light:
  /// tone 90), fading to the page colour below. Text stays white / near
  /// black over it.
  final Color washDark;
  final Color washLight;

  Color accent(bool light) => light ? accentLight : accentDark;
  Color wash(bool light) => light ? washLight : washDark;

  /// Text or glyph colour drawn on [accent] (the play button's glyph).
  Color onAccent(bool light) {
    final Color a = accent(light);
    const Color dark = Color(0xFF111113);
    const Color white = Color(0xFFFFFFFF);
    return contrastRatio(dark, a) >= contrastRatio(white, a) ? dark : white;
  }

  /// Pure function of the cover's colours (tested without an image).
  factory ArtworkPalette.fromColors(ArtworkColors c) {
    final Hct p = Hct.fromInt(c.primary.toARGB32());
    final Hct d = Hct.fromInt(c.dominant.toARGB32());
    // A grey cover gives a grey accent; keep a little chroma off the wash
    // so it never looks dirty.
    Color tone(Hct h, double t, {double maxChroma = 200}) =>
        Color(Hct.from(h.hue, h.chroma.clamp(0, maxChroma), t).toInt());
    final double darkTone = p.tone < 62 ? 62 : p.tone.clamp(62, 85).toDouble();
    final double lightTone = p.tone > 40 ? 40 : p.tone.clamp(25, 40).toDouble();
    // The wash follows the colour covering most of the cover when it has
    // real colour, otherwise the primary.
    final Hct washBase = d.chroma >= 12 ? d : p;
    return ArtworkPalette(
      accentDark: tone(p, darkTone),
      accentLight: tone(p, lightTone),
      washDark: tone(washBase, 22, maxChroma: 48),
      washLight: tone(washBase, 90, maxChroma: 24),
    );
  }

  static Future<ArtworkPalette?> load(String artPath) async {
    if (artPath.isEmpty || !await artAvailable(artPath)) return null;
    final ArtworkColors? c = await ArtworkColors.fromProvider(
      artImage(artPath),
    );
    return c == null ? null : ArtworkPalette.fromColors(c);
  }

  @override
  bool operator ==(Object other) =>
      other is ArtworkPalette &&
      other.accentDark == accentDark &&
      other.accentLight == accentLight &&
      other.washDark == washDark &&
      other.washLight == washLight;

  @override
  int get hashCode => Object.hash(accentDark, accentLight, washDark, washLight);
}

/// The palette of one artwork; kept while anything watches it, and the
/// colours themselves are cached by [ArtworkColors] across songs.
final artworkPaletteProvider = FutureProvider.autoDispose
    .family<ArtworkPalette?, String>((ref, artPath) async {
      try {
        return await ArtworkPalette.load(artPath);
      } catch (_) {
        return null;
      }
    });

/// Contrast ratio of two opaque colours (WCAG).
double contrastRatio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
