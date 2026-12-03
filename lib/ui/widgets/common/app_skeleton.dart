import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/glass/glass_quality.dart';
import 'package:nova_player/core/theme/nova_ink.dart';
import 'package:nova_player/core/motion/pause_when_offscreen.dart';
import 'package:flutter/material.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Whether loading skeletons stay still (no sweeping highlight): with
/// Reduce effects on, on slower phones while Reduce effects is untouched,
/// and when the system turns animations off.
bool appSkeletonStill({
  required bool? reduceEffects,
  required bool lowEnd,
  required bool reducedMotion,
}) => reducedMotion || (reduceEffects ?? lowEnd);

/// Whether skeletons are still right now (see [appSkeletonStill]).
final skeletonStillProvider = Provider<bool>((ref) {
  final bool? reduce = ref.watch(
    novaFeatureSettingsProvider.select((s) => s.reduceEffects),
  );
  return appSkeletonStill(
    reduceEffects: reduce,
    lowEnd: ref.watch(deviceLowEndProvider),
    reducedMotion: false,
  );
});

/// [Skeletonizer] with the app's one shimmer: faint bones in the page's
/// ink, with a highlight tinted by the accent colour. Every loading skeleton
/// (Home, Search, Songs, lyrics) goes through here so they all pulse alike.
///
/// Cheap by design: one gradient sweep per skeleton, paused while scrolled
/// off screen, and a still fill (nothing per frame) on slower phones, with
/// Reduce effects and with system animations off.
class AppSkeleton extends ConsumerWidget {
  const AppSkeleton({
    super.key,
    required this.child,
    this.justifyMultiLineText = true,
    this.textBoneBorderRadius,
  });

  final Widget child;
  final bool justifyMultiLineText;
  final TextBoneBorderRadius? textBoneBorderRadius;

  /// The effect for the current look: [still] gives a plain fill.
  static PaintingEffect effectFor({
    required bool still,
    required Color accent,
  }) {
    final Color base = NovaInk.fg.withValues(alpha: 0.07);
    if (still) return SolidColorEffect(color: base);
    return ShimmerEffect(
      baseColor: base,
      highlightColor: Color.lerp(
        NovaInk.fg,
        accent,
        0.35,
      )!.withValues(alpha: 0.2),
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = Theme.of(context).colorScheme.primary;
    final bool still =
        Motion.reducedOf(context) || ref.watch(skeletonStillProvider);
    // The shimmer loops forever: pause it while scrolled off screen.
    return ExcludeSemantics(
      child: PauseWhenOffscreen(
        child: Skeletonizer(
          ignorePointers: true,
          justifyMultiLineText: justifyMultiLineText,
          textBoneBorderRadius: textBoneBorderRadius,
          effect: effectFor(still: still, accent: accent),
          child: child,
        ),
      ),
    );
  }
}
