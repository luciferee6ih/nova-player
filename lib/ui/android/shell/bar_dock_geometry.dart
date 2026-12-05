import 'dart:ui' show Rect, Size, lerpDouble;

import 'package:nova_player/ui/android/shell/music_bar/fluid_player_motion.dart';
import 'package:nova_player/ui/android/shell/pill_navbar.dart';

/// Height of the folded bar with the mini player docked in it.
double liquidDockedHeight({required bool compact}) => compact ? 46 : 54;

/// Where the mini player rests above the Liquid Glass tab bar.
Rect dockedMiniFromRect({
  required Size screen,
  required double systemBottom,
  required bool compact,
}) {
  final double navbar = PillNavbarMetrics.totalHeight(
    compact: compact,
    systemBottom: systemBottom,
  );
  final double bottom = screen.height - (navbar + 4.0);
  return Rect.fromLTRB(
    FluidPlayerGeometry.miniMargin,
    bottom - FluidPlayerGeometry.miniHeight,
    screen.width - FluidPlayerGeometry.miniMargin,
    bottom,
  );
}

/// The folded tab bar's middle piece: between the round current-tab
/// button and the round Search button (mirrored in RTL).
Rect dockedMiniToRect({
  required Size screen,
  required double systemBottom,
  required bool compact,
  required bool rtl,
}) {
  const double m = PillNavbarMetrics.horizontalMargin;
  const double g = PillNavbarMetrics.gap;
  final double h = liquidDockedHeight(compact: compact);
  final double bottom =
      screen.height -
      (PillNavbarMetrics.bottomMargin(compact: compact) + systemBottom);
  final double w = screen.width - 2 * m;
  final double start = h + g;
  final double width = (w - start - (h + g)).clamp(1.0, w);
  final double left = rtl ? m + w - start - width : m + start;
  return Rect.fromLTWH(left, bottom - h, width, h);
}

/// 1.1.2: the mini player's panel while it docks ([d] 0 = at rest above
/// the bar, 1 = the bar's middle piece). [d] is already curved (it is the
/// fold controller's value), so this is a plain lerp: the panel's every
/// edge moves monotonically with [d] and never jumps.
Rect dockedMiniRect(Rect from, Rect to, double d) =>
    Rect.lerp(from, to, d.clamp(0.0, 1.0))!;

/// Uniform scale of the mini bar's content at dock amount [d]: it goes
/// from the resting height to the docked height (never non-uniform, so
/// the text and cover are never squashed).
double dockedMiniContentScale(Rect from, Rect to, double d) =>
    lerpDouble(1.0, to.height / from.height, d.clamp(0.0, 1.0))!;

/// One scroll update's effect on the tab bar fold: the new run of travel
/// in the current direction, and whether to fold (true), open (false) or
/// leave it (null).
typedef FoldStep = ({double run, bool? collapsed});

/// The fold decision for a scroll update (1.1.2). [run] is the travel in
/// the current direction so far; [delta] this update's travel (down
/// positive). Folds after 28 px down (past 80 px from the top), opens after
/// 36 px up or within 24 px of the top. A fast scroll (a flick: more than
/// 24 px in one frame) decides at once, at half the run. While the list is
/// beyond either end (overscroll, its bounce back) nothing changes and the
/// run restarts, so the bounce at the end of a list never opens the bar.
FoldStep tabBarFoldDecision({
  required double run,
  required double delta,
  required double pixels,
  required double min,
  required double max,
}) {
  if (pixels <= min + 24) return (run: 0.0, collapsed: false);
  if (pixels > max) return (run: 0.0, collapsed: null);
  if (delta == 0) return (run: run, collapsed: null);
  double r = ((delta > 0) != (run > 0)) ? 0.0 : run;
  r += delta;
  final bool fast = delta.abs() > 24;
  final double down = fast ? 14 : 28;
  final double up = fast ? 18 : 36;
  if (r > down && pixels > 80) return (run: r, collapsed: true);
  if (r < -up) return (run: r, collapsed: false);
  return (run: r, collapsed: null);
}
