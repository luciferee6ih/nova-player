import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/services/device_performance.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';

/// How a [LiquidGlass] surface is actually drawn on this phone right now.
enum GlassQuality {
  /// Refraction lens shader + light frost + rim light (Impeller only).
  lens,

  /// Frosted blur with saturation boost + painted rim light.
  blur,

  /// A lighter blur for slower phones (Redmi 12 class): smaller sigma.
  lite,

  /// No backdrop read at all: an opaque tinted fill + rim light.
  solid;

  bool get seesThrough => this != solid;
}

/// The decision on its own, for tests.
GlassQuality resolveGlassQuality({
  required GlassMode mode,
  required bool? reduceEffects,
  required bool lowEnd,
  required bool shaderSupported,
  bool disableAnimations = false,
}) {
  switch (mode) {
    case GlassMode.solid:
      return GlassQuality.solid;
    case GlassMode.blur:
      return lowEnd ? GlassQuality.lite : GlassQuality.blur;
    case GlassMode.lens:
      return shaderSupported ? GlassQuality.lens : GlassQuality.blur;
    case GlassMode.auto:
      // The user's own "Reduce effects" wins over the guess.
      if (reduceEffects == true) return GlassQuality.solid;
      if (reduceEffects == null && lowEnd) return GlassQuality.lite;
      return shaderSupported ? GlassQuality.lens : GlassQuality.blur;
  }
}

/// Overrides the shader check (tests, golden screenshots).
@visibleForTesting
bool? debugShaderFilterSupported;

bool get _shaderSupported {
  final override = debugShaderFilterSupported;
  if (override != null) return override;
  try {
    return ui.ImageFilter.isShaderFilterSupported;
  } catch (_) {
    return false;
  }
}

/// The glass quality for the whole app. Rebuilds only when the setting
/// changes.
final glassQualityProvider = Provider<GlassQuality>((ref) {
  final mode = ref.watch(
    novaFeatureSettingsProvider.select((s) => s.glassMode),
  );
  final reduce = ref.watch(
    novaFeatureSettingsProvider.select((s) => s.reduceEffects),
  );
  return resolveGlassQuality(
    mode: mode,
    reduceEffects: reduce,
    lowEnd: DevicePerformance.isLowEnd,
    shaderSupported: _shaderSupported,
  );
});
