import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/theme/artwork_palette.dart';
import 'package:nova_player/core/utils/artwork_colors.dart';

ArtworkColors _art(Color primary, Color dominant) => ArtworkColors(
  primary: primary,
  secondary: primary,
  accents: [primary],
  dominant: dominant,
);

void main() {
  const darkPage = Color(0xFF000000);
  const lightPage = Color(0xFFF2F2F7);
  const covers = <(Color, Color)>[
    (Color(0xFF1A237E), Color(0xFF0D0D30)), // deep blue cover
    (Color(0xFFFFEB3B), Color(0xFFFFF9C4)), // bright yellow
    (Color(0xFFE53935), Color(0xFF3E2723)), // red on brown
    (Color(0xFF808080), Color(0xFF202020)), // grey
    (Color(0xFF1ED760), Color(0xFF0B3D1E)), // green
  ];

  test('accents stay readable on both pages', () {
    for (final (p, d) in covers) {
      final pal = ArtworkPalette.fromColors(_art(p, d));
      expect(
        contrastRatio(pal.accentDark, darkPage),
        greaterThan(4.5),
        reason: 'dark accent for $p',
      );
      expect(
        contrastRatio(pal.accentLight, lightPage),
        greaterThan(4.5),
        reason: 'light accent for $p',
      );
    }
  });

  test('text stays readable over the wash', () {
    for (final (p, d) in covers) {
      final pal = ArtworkPalette.fromColors(_art(p, d));
      expect(
        contrastRatio(const Color(0xFFFFFFFF), pal.washDark),
        greaterThan(7),
        reason: 'white on dark wash for $p',
      );
      expect(
        contrastRatio(const Color(0xFF111113), pal.washLight),
        greaterThan(7),
        reason: 'ink on light wash for $p',
      );
      expect(
        contrastRatio(pal.onAccent(false), pal.accentDark),
        greaterThan(3),
      );
    }
  });

  test('keeps the cover hue (tinted, not grey)', () {
    final pal = ArtworkPalette.fromColors(
      _art(const Color(0xFFE53935), const Color(0xFF3E2723)),
    );
    final c = pal.accentDark;
    expect(c.r, greaterThan(c.g));
    expect(c.r, greaterThan(c.b));
  });

  test('same colours give an equal palette (no rebuild between frames)', () {
    final a = ArtworkPalette.fromColors(
      _art(const Color(0xFF1A237E), const Color(0xFF0D0D30)),
    );
    final b = ArtworkPalette.fromColors(
      _art(const Color(0xFF1A237E), const Color(0xFF0D0D30)),
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });
}
