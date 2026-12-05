import 'package:flutter/widgets.dart';
import 'package:nova_player/core/services/device_performance.dart';

/// NOVA's shared motion system (1.1.1): every sheet, dialog, menu, page,
/// bar fold and small state change takes its duration and curve from here,
/// so the app moves one way.
///
/// - [enter] decelerates into place (things arriving), [exit] accelerates
///   away (things leaving), [standard] for things that move between two
///   resting places. None of them overshoot: geometry driven by these never
///   goes past its ends (an overshooting curve used to push the folding tab
///   bar past full size on the way back).
/// - [of] / [scaled] shorten everything on slower phones and with Reduce
///   effects, and make it instant with the system's animations off.
abstract final class NovaMotion {
  /// Chip, toggle, icon and colour changes.
  static const Duration quick = Duration(milliseconds: 160);

  /// Menus, dialogs, small panels, list inserts.
  static const Duration short = Duration(milliseconds: 220);

  /// Sheets and overlays opening.
  static const Duration sheet = Duration(milliseconds: 340);

  /// Sheets and overlays closing (a little quicker than opening).
  static const Duration sheetExit = Duration(milliseconds: 260);

  /// Page routes.
  static const Duration page = Duration(milliseconds: 320);

  /// The tab bar folding into three pieces / opening back, and the mini
  /// player docking with it (one controller drives both).
  static const Duration barFold = Duration(milliseconds: 360);

  /// Arriving: fast start, long soft landing (emphasised decelerate).
  static const Curve enter = Cubic(0.05, 0.7, 0.1, 1.0);

  /// Leaving: soft start, quick finish (emphasised accelerate).
  static const Curve exit = Cubic(0.3, 0.0, 0.8, 0.15);

  /// Between two resting places.
  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);

  /// The bar fold, both ways: starts from rest and glides to a soft stop,
  /// no overshoot. (1.1.2: the old spring-shaped curve began at its top
  /// speed, ~16 px in the first frame, which read as a jump.)
  static const Curve fold = Cubic(0.3, 0.0, 0.15, 1.0);

  /// Spring for sheets that follow a finger and are let go.
  static final SpringDescription sheetSpring =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 520.0,
        ratio: 0.9,
      );

  /// [d] for this phone and these settings: instant with animations off,
  /// 70 % on slower phones or with Reduce effects.
  static Duration scaled(
    Duration d, {
    bool disableAnimations = false,
    bool reduceEffects = false,
  }) {
    if (disableAnimations) return Duration.zero;
    if (reduceEffects || DevicePerformance.isLowEnd) {
      return Duration(microseconds: (d.inMicroseconds * 0.7).round());
    }
    return d;
  }

  /// [d] for the current context (system animations, slower phone).
  static Duration of(BuildContext context, Duration d) =>
      scaled(d, disableAnimations: MediaQuery.disableAnimationsOf(context));
}
