import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';

/// Scale of the cover while paused (Appearance > Shrink cover on pause).
const double kPauseShrinkScale = 0.85;

/// 1.1.2 Appearance > Shrink cover on pause (off by default): the full
/// player's cover settles to [kPauseShrinkScale] with a soft shadow while
/// paused and springs back on play. A transform and a painted shadow only
/// (no layout); instant with reduced motion; nothing at all when off.
class PauseShrink extends ConsumerStatefulWidget {
  const PauseShrink({
    super.key,
    required this.child,
    this.radius = 16,
    this.alignment = Alignment.center,
  });

  final Widget child;

  /// Corner radius of the shadow (the cover's own).
  final double radius;
  final Alignment alignment;

  @override
  ConsumerState<PauseShrink> createState() => _PauseShrinkState();
}

class _PauseShrinkState extends ConsumerState<PauseShrink>
    with SingleTickerProviderStateMixin {
  /// 0 = full size (playing or off), 1 = shrunk.
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: _target,
  );

  static final SpringDescription _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 260,
    ratio: 0.78,
  );

  double get _target {
    final bool on = ref.read(
      novaFeatureSettingsProvider.select((s) => s.pauseCoverShrink),
    );
    final bool playing = ref.read(playbackProvider.select((s) => s.isPlaying));
    return on && !playing ? 1.0 : 0.0;
  }

  void _retarget() {
    final double t = _target;
    if (Motion.reducedOf(context) || !TickerMode.of(context)) {
      _c.value = t;
      return;
    }
    _c.animateWith(SpringSimulation(_spring, _c.value, t, _c.velocity));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(playbackProvider.select((s) => s.isPlaying), (_, _) {
      _retarget();
    });
    ref.listen(
      novaFeatureSettingsProvider.select((s) => s.pauseCoverShrink),
      (_, _) => _retarget(),
    );
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final double t = _c.value;
        final double scale = 1 - (1 - kPauseShrinkScale) * t;
        return Transform.scale(
          key: const ValueKey('pause_shrink'),
          scale: scale,
          alignment: widget.alignment,
          child: CustomPaint(
            painter: _ShadowPainter(t.clamp(0.0, 1.0), widget.radius),
            child: child,
          ),
        );
      },
    );
  }
}

class _ShadowPainter extends CustomPainter {
  _ShadowPainter(this.t, this.radius);

  final double t;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0.01) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size)
            .deflate(size.shortestSide * 0.04)
            .shift(Offset(0, size.shortestSide * 0.05)),
        Radius.circular(radius),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45 * t)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => old.t != t || old.radius != radius;
}
