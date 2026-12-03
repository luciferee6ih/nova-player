import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/rendering.dart' show Rect;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Notifier, NotifierProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'player_expand_provider.g.dart';

// The Fluid Player's expand progress (0 = mini bar, 1 = full player).
//
// A ValueNotifier rather than provider state on purpose: it changes on every
// animation frame and drag event, and routing that through Riverpod rebuilt
// every widget that watched it (the whole mini bar, the navbar stack, the
// artwork) once per frame. Listen to it with ValueListenableBuilder around a
// prebuilt child so only the thin wrapper that actually moves reruns, and
// read `.value` for one-off checks (back button, position reporting).
@Riverpod(keepAlive: true)
ValueNotifier<double> playerExpandProgress(Ref ref) {
  final notifier = ValueNotifier<double>(0.0);
  ref.onDispose(notifier.dispose);
  return notifier;
}

// The expanded artwork's real, measured rect (relative to the player's root),
// reported by PositionReporter once AndroidExpandedPlayer has fully expanded
// at least once. Consumed by the slide-gesture morph animation in
// PremiumMusicBar so the handoff between the animated placeholder and the
// real artwork widget lands exactly where the real one renders, instead of
// guessing at the real layout's dimensions with hardcoded constants.
@Riverpod(keepAlive: true)
class PlayerArtworkRect extends _$PlayerArtworkRect {
  @override
  Rect? build() => null;

  void set(Rect? value) => state = value;
}

@Riverpod(keepAlive: true)
class PlayerCollapseTrigger extends _$PlayerCollapseTrigger {
  @override
  int build() => 0;

  void bump() => state++;
}

// How far the open Fluid Player sheet is pulled down by the finger, as a
// fraction of the screen height (0 = fully open, 1 = off the bottom). The
// sheet moves as one piece (background, top bar, controls) while the expand
// progress stays 1, so the screen beneath must be drawn again as soon as
// this is above 0, and the navbar fades back in with it.
final playerSheetDragProvider = Provider<ValueNotifier<double>>((ref) {
  final notifier = ValueNotifier<double>(0.0);
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// Bumped to open the player from outside the music bar (the mini player
/// docked in the collapsed tab bar). The music bar listens and opens.
final playerOpenTriggerProvider = NotifierProvider<PlayerOpenTrigger, int>(
  PlayerOpenTrigger.new,
);

class PlayerOpenTrigger extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// How far the mini player is docked into the collapsed tab bar (0 = above
/// the bar, 1 = the bar's middle piece). Written by the shell, read by the
/// music bar so the bar it draws under a closing player sheet lands where
/// the mini player will rest (above the bar, or in the docked pill).
final playerMiniDockProvider = Provider<ValueNotifier<double>>((ref) {
  final notifier = ValueNotifier<double>(0.0);
  ref.onDispose(notifier.dispose);
  return notifier;
});
