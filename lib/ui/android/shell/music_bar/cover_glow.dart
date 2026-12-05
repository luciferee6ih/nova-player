import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

/// Size of the pre-blurred glow image (it is drawn much larger, which only
/// softens it further).
const int _glowSize = 48;

/// Settings > Appearance > Cover glow (1.1.2, off by default): the playing
/// cover decoded at 24 px and blurred once into a small image, cached per
/// cover (kept while the bar shows it). Nothing blurs per frame: the bar
/// only paints this image under itself.
final coverGlowImageProvider = FutureProvider.autoDispose
    .family<ui.Image?, String>((ref, artPath) async {
      final ui.Image? image = await _render(artImage(artPath));
      ref.onDispose(() => image?.dispose());
      return image;
    });

/// The glow for the playing song while the setting is on, else null.
final miniCoverGlowProvider = Provider.autoDispose<ui.Image?>((ref) {
  if (!ref.watch(novaFeatureSettingsProvider.select((s) => s.miniCoverGlow))) {
    return null;
  }
  final String? art = ref.watch(
    playbackProvider.select((s) => s.currentSong?.artPath),
  );
  if (art == null || art.isEmpty) return null;
  return ref.watch(coverGlowImageProvider(art)).value;
});

Future<ui.Image?> _render(ImageProvider provider) async {
  final completer = Completer<ui.Image?>();
  final ImageStream stream = ResizeImage(
    provider,
    width: 24,
    height: 24,
  ).resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      completer.complete(info.image);
    },
    onError: (_, _) {
      stream.removeListener(listener);
      completer.complete(null);
    },
  );
  stream.addListener(listener);
  final ui.Image? small = await completer.future;
  if (small == null) return null;
  try {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const double s = _glowSize * 1.0;
    // Drawn inset and blurred, so the colours bleed to soft edges.
    canvas.drawImageRect(
      small,
      Rect.fromLTWH(0, 0, small.width * 1.0, small.height * 1.0),
      const Rect.fromLTWH(s * 0.2, s * 0.2, s * 0.6, s * 0.6),
      Paint()
        ..filterQuality = FilterQuality.low
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
    );
    final picture = recorder.endRecording();
    final ui.Image out = await picture.toImage(_glowSize, _glowSize);
    picture.dispose();
    return out;
  } finally {
    small.dispose();
  }
}

/// Paints the pre-blurred cover glow spread under the mini player [rect].
class CoverGlowPainter extends CustomPainter {
  CoverGlowPainter({
    required this.image,
    required this.rect,
    required this.opacity,
  });

  final ui.Image image;
  final Rect rect;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final Rect to = Rect.fromCenter(
      center: rect.center + const Offset(0, 6),
      width: rect.width + 56,
      height: rect.height * 2.2,
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width * 1.0, image.height * 1.0),
      to,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Colors.white.withValues(alpha: 0.85 * opacity),
    );
  }

  @override
  bool shouldRepaint(CoverGlowPainter old) =>
      !identical(old.image, image) ||
      old.rect != rect ||
      old.opacity != opacity;
}
