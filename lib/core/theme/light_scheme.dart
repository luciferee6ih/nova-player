import 'package:flutter/material.dart';

/// Contrast ratio of two colours (WCAG 2).
double contrastRatio(Color a, Color b) {
  final double la = a.computeLuminance(), lb = b.computeLuminance();
  final double hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// [color] darkened (toward black, keeping its hue) until it reaches
/// [minRatio] against [background].
Color ensureContrast(Color color, Color background, {double minRatio = 4.5}) {
  Color c = color;
  for (int i = 0; i < 20 && contrastRatio(c, background) < minRatio; i++) {
    c = Color.lerp(c, Colors.black, 0.08)!;
  }
  return c;
}

/// NOVA's day theme from the dark scheme the app builds (its accent, from
/// the settings or the artwork): a light grouped-grey page (#F2F2F7), white
/// cards, near-black text, and the accent darkened for text and icons so
/// it stays readable (#1ED760 becomes about #0F7F37).
ColorScheme lightColorSchemeFrom(ColorScheme dark) {
  const Color page = Color(0xFFF2F2F7);
  final Color primary = ensureContrast(dark.primary, page);
  return ColorScheme.fromSeed(
    seedColor: dark.primary,
    brightness: Brightness.light,
    primary: primary,
    onPrimary: Colors.white,
    surface: page,
    onSurface: const Color(0xFF111113),
    onSurfaceVariant: const Color(0xFF3C3C43),
    surfaceContainer: Colors.white,
    surfaceContainerLow: const Color(0xFFF7F7FA),
    surfaceContainerHigh: Colors.white,
    surfaceContainerHighest: const Color(0xFFE5E5EA),
    outline: const Color(0x3D000000),
    outlineVariant: const Color(0x1F000000),
  );
}
