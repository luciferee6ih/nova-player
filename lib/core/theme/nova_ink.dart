import 'package:flutter/material.dart';

/// NOVA's text, icon and surface colours for the current theme (1.5: light
/// "day" mode next to the dark one).
///
/// Static on purpose: the app used `Colors.white` for text and icons in
/// hundreds of places, many without a BuildContext at hand (helpers, style
/// constants). [NovaInkScope] sets [isLight] at the top of the app and
/// rebuilds the whole tree once when the brightness changes, so every
/// widget reading these getters picks the new colours up. Things drawn on
/// artwork, on the green accent or on a dark scrim keep plain white/black.
abstract final class NovaInk {
  /// Set by [NovaInkScope] (and tests/screenshots).
  static bool isLight = false;

  static bool get _light => isLight;

  /// Main text and icons.
  static Color get fg => _light ? const Color(0xFF111113) : Colors.white;

  /// Secondary text (Colors.white70 in dark).
  static Color get fg70 =>
      _light ? const Color(0xFF3C3C43) : const Color(0xB3FFFFFF);

  /// Tertiary text and inactive icons (white54).
  static Color get fg54 =>
      _light ? const Color(0xFF5C5C63) : const Color(0x8AFFFFFF);

  /// Hints and disabled text (white38). Light value keeps >= 4.5:1 on the
  /// page so hints stay readable.
  static Color get fg38 =>
      _light ? const Color(0xFF6B6B70) : const Color(0x61FFFFFF);

  /// Strong dividers, outlines (white24).
  static Color get fg24 =>
      _light ? const Color(0x3D000000) : const Color(0x3DFFFFFF);

  /// Hairlines and faint fills (white12 / white10).
  static Color get fg12 =>
      _light ? const Color(0x1F000000) : const Color(0x1FFFFFFF);
  static Color get fg10 =>
      _light ? const Color(0x14000000) : const Color(0x1AFFFFFF);

  /// The page behind everything (pure black in dark).
  static Color get page => _light ? const Color(0xFFF2F2F7) : Colors.black;

  /// Raised surfaces: cards, sheets, grouped sections.
  static Color get card => _light ? Colors.white : const Color(0xFF1C1C1E);

  /// The opposite of [fg]: what the page is made of, for "inverted" chips.
  static Color get onFg => _light ? Colors.white : Colors.black;

  /// The brand green #1ED760 as a fill (buttons, switches, the selected
  /// lens). Text and glyphs on it are black in both themes (10.9:1).
  static const Color accentFill = Color(0xFF1ED760);

  /// The green for text and icons on the page: #1ED760 is only 1.7:1 on
  /// the light page, so light mode uses #0F7F37 (4.6:1 on #F2F2F7, 5.1:1 on
  /// white).
  static Color get accentInk =>
      _light ? const Color(0xFF0F7F37) : const Color(0xFF1ED760);
}

/// Keeps [NovaInk] in step with the app's [Theme] brightness and rebuilds
/// everything below once when it changes (System / Light / Dark switch, or
/// the phone's own dark mode when following it).
class NovaInkScope extends StatefulWidget {
  const NovaInkScope({super.key, required this.child});

  final Widget child;

  @override
  State<NovaInkScope> createState() => _NovaInkScopeState();
}

class _NovaInkScopeState extends State<NovaInkScope> {
  bool? _lastLight;

  @override
  Widget build(BuildContext context) {
    final bool light = Theme.of(context).brightness == Brightness.light;
    NovaInk.isLight = light;
    if (_lastLight != null && _lastLight != light) {
      // Widgets reading NovaInk don't depend on Theme: mark them all.
      void mark(Element e) {
        e.markNeedsBuild();
        e.visitChildren(mark);
      }

      (context as Element).visitChildren(mark);
    }
    _lastLight = light;
    return widget.child;
  }
}
