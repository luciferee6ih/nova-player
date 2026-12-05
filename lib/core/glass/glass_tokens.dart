import 'package:nova_player/core/theme/cover_tint.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

/// Design tokens of NOVA's iOS 26 style Liquid Glass: one place for the
/// radii, blur, tint, rim light, shadow and motion every glass surface uses.
abstract final class GlassTokens {
  // Radii (logical pixels). Glass is always strongly rounded: capsules for
  // bars and controls, large continuous corners for cards and sheets.
  static const double radiusCapsule = 999;
  static const double radiusSheet = 34;
  static const double radiusCard = 26;
  static const double radiusControl = 18;
  static const double radiusSmall = 12;

  // Heights of the floating chrome.
  static const double tabBarHeight = 62;
  static const double tabBarCollapsedHeight = 48;
  static const double controlHeight = 44;
  static const double searchFieldHeight = 42;
  static const double navBarHeight = 52;

  /// Outer margin of floating glass from the screen edges.
  static const double edgeMargin = 16;

  // Blur (Gaussian sigma).
  static const double blurSigma = 22;
  static const double blurSigmaLite = 12;
  static const double lensBlurSigma = 6;

  /// Saturation boost of what's seen through the glass (1 = unchanged).
  static const double saturation = 1.7;

  // Tint strength laid over the backdrop.
  static const double tintDark = 0.42;
  static const double tintLight = 0.55;

  /// Tint strength of coloured glass (accent buttons, dense sheets).
  static const double tintColored = 0.82;

  /// Opacity of the solid fallback (Reduce effects).
  static const double solidOpacity = 0.96;

  // Lens (refraction) shape.
  static const double lensDepth = 18;
  static const double lensBend = 14;
  static const double lensSplit = 0.18;

  /// Liquid glass (1.1.2, bottom cluster): magnification of what is seen
  /// through it and the light frost under the lens.
  static const double liquidZoom = 1.06;
  static const double liquidBlurSigma = 2;

  // Rim light.
  static const double rimStrength = 0.55;
  static const double rimWidth = 1.4;

  // Soft shadow under floating glass.
  static const double shadowBlur = 28;
  static const double shadowOffsetY = 10;
  static const double shadowOpacityDark = 0.45;
  static const double shadowOpacityLight = 0.14;

  /// NOVA's selection colour.
  static const Color accent = Color(0xFF1ED760);

  /// The accent as text / icon colour on glass or the page: #1ED760 on
  /// dark, #0F7F37 on light (4.6:1 on the light page; #1ED760 is 1.7:1).
  /// With the app-wide cover tint on, the cover's accent instead (already
  /// contrast-fitted per theme by ArtworkPalette).
  static Color accentInkOf(BuildContext context) => CoverTint.accentOf(
    context,
    Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF0F7F37)
        : accent,
  );

  // Motion: iOS-like springs.
  /// Quick, slightly bouncy: presses, toggles, tab selection.
  static const SpringDescription springSnappy = SpringDescription(
    mass: 1,
    stiffness: 520,
    damping: 32,
  );

  /// Softer, for bars that shrink and grow and sheets that settle.
  static const SpringDescription springSmooth = SpringDescription(
    mass: 1,
    stiffness: 260,
    damping: 30,
  );

  /// Lively, for the selection lens jumping between tabs.
  static const SpringDescription springBouncy = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 28,
  );

  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 480);

  /// Curve that approximates [springSmooth] for implicit animations.
  static const Curve curve = Curves.easeOutCubic;

  /// Curve with a small overshoot, like [springBouncy].
  static const Curve curveBouncy = Curves.easeOutBack;

  /// How much a pressed glass control grows (iOS 26 glass swells on touch).
  static const double pressScale = 1.06;
}
