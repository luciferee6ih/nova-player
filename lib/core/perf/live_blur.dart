import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';

/// Whether live blur (anything that blurs pixels on every frame: a
/// BackdropFilter, a blurred ImageFiltered) may be drawn here: the app's
/// [liveBlurAllowedProvider], or a [GlassQualityOverride] above (previews,
/// screenshots).
bool liveBlurAllowed(BuildContext context, WidgetRef ref) {
  final GlassQuality? forced = GlassQualityOverride.of(context);
  if (forced != null) return forced.seesThrough;
  return ref.watch(liveBlurAllowedProvider);
}

/// A [BackdropFilter] blur that is only drawn where live blur is allowed.
/// Elsewhere (slower phones on Auto, Reduce effects) [child] is drawn on
/// [fallbackColor] instead: a translucent solid fill, no backdrop read, no
/// offscreen layer.
class MaybeBackdropBlur extends ConsumerWidget {
  const MaybeBackdropBlur({
    super.key,
    required this.sigma,
    required this.child,
    this.fallbackColor,
    this.enabled = true,
    this.saturate = false,
  });

  final double sigma;
  final Widget child;

  /// Painted under [child] when the blur is skipped (null: nothing).
  final Color? fallbackColor;

  /// The caller's own switch (an animation at rest, a setting).
  final bool enabled;

  /// Adds the glass's saturation boost to the blur.
  final bool saturate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled || sigma <= 0.01 || !liveBlurAllowed(context, ref)) {
      final c = fallbackColor;
      return c == null ? child : ColoredBox(color: c, child: child);
    }
    return BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    );
  }
}

/// A blurred [ImageFiltered] that is only drawn where live blur is allowed;
/// elsewhere [child] is drawn as it is (or [fallback] when given, such as a
/// dimmer copy). Use pre-blurred cached images (BlurredBackgroundArt) for
/// anything large instead.
class MaybeImageBlur extends ConsumerWidget {
  const MaybeImageBlur({
    super.key,
    required this.sigma,
    required this.child,
    this.fallback,
    this.tileMode,
  });

  final double sigma;
  final Widget child;
  final Widget? fallback;
  final TileMode? tileMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!liveBlurAllowed(context, ref)) return fallback ?? child;
    // Always the same tree while allowed (enabled toggles), so a blur that
    // fades to 0 never remounts its child.
    return ImageFiltered(
      enabled: sigma > 0.01,
      imageFilter: ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: tileMode,
      ),
      child: child,
    );
  }
}

/// [liveBlurAllowed] for widgets without a WidgetRef. Read once per build
/// (not watched): fine for transitions that are short-lived.
bool liveBlurAllowedOf(BuildContext context) {
  final GlassQuality? forced = GlassQualityOverride.of(context);
  if (forced != null) return forced.seesThrough;
  try {
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(liveBlurAllowedProvider);
  } catch (_) {
    return true;
  }
}
