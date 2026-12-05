import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/domain/progress_bar_style.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';

/// The wavy (squiggly) played part of the seek bar for the player styles
/// that draw their own bar (Immersive, NOVA v2, Linear / Card), driven by
/// the same Settings > Now playing > Progress bar style values as the
/// classic bar: wave on/off, height, length, speed, from the start, keep
/// while paused. With the wave off it shows [flat], the style's own bar,
/// unchanged.
///
/// Paint only: the wave's phase is read at paint time, so moving it only
/// repaints this bar; the ticker runs only while the wave is visible and
/// moving, and not at all with reduced motion.
class SeekWave extends ConsumerStatefulWidget {
  const SeekWave({
    super.key,
    required this.fraction,
    required this.fill,
    required this.track,
    required this.thickness,
    required this.flat,
    this.painter,
  });

  /// A painter for a bar that is not a straight line (the Arc style's
  /// ellipse); gets the animated wave height, the wave length and the
  /// phase. Null: the straight [SeekWavePainter].
  final CustomPainter Function(
    double amplitude,
    double waveLength,
    ValueListenable<double> phase,
  )?
  painter;

  /// Played part, 0..1 (left to right).
  final double fraction;
  final Color fill;
  final Color track;

  /// Line thickness (the style's own bar height).
  final double thickness;

  /// The style's flat bar, shown when the wave is off.
  final Widget flat;

  /// Same ramp as the classic bar: the wave grows in between 12% and 18%.
  static double startRamp(double progress) =>
      Curves.easeInOut.transform(((progress - 0.12) / 0.06).clamp(0.0, 1.0));

  @override
  ConsumerState<SeekWave> createState() => _SeekWaveState();
}

class _SeekWaveState extends ConsumerState<SeekWave>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final ValueNotifier<double> _phase = ValueNotifier(0);
  Duration _last = Duration.zero;
  double _speed = 0;

  void _onTick(Duration elapsed) {
    final double dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _phase.value = (_phase.value + dt * _speed) % 1.0;
  }

  void _run(bool moving) {
    if (moving && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!moving && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ProgressBarStyle style = ref.watch(
      settingsProvider.select(ProgressBarStyle.fromSettings),
    );
    final bool playing = ref.watch(playbackProvider.select((s) => s.isPlaying));
    if (!style.wave) {
      _run(false);
      return widget.flat;
    }
    final bool show = playing || style.freezeWhenPaused;
    final double target = show
        ? style.waveHeight *
              (style.waveFromStart ? 1.0 : SeekWave.startRamp(widget.fraction))
        : 0.0;
    _speed = style.waveSpeed;
    _run(
      playing &&
          target > 0 &&
          style.waveSpeed > 0 &&
          !Motion.reducedOf(context) &&
          TickerMode.of(context),
    );
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
        builder: (context, amplitude, _) => CustomPaint(
          key: const ValueKey('seek_wave'),
          size: Size.infinite,
          painter:
              widget.painter?.call(amplitude, style.waveLength, _phase) ??
              SeekWavePainter(
                fraction: widget.fraction,
                amplitude: amplitude,
                waveLength: style.waveLength,
                thickness: widget.thickness,
                fill: widget.fill,
                track: widget.track,
                phase: _phase,
              ),
        ),
      ),
    );
  }
}

class SeekWavePainter extends CustomPainter {
  SeekWavePainter({
    required this.fraction,
    required this.amplitude,
    required this.waveLength,
    required this.thickness,
    required this.fill,
    required this.track,
    required this.phase,
  }) : super(repaint: phase);

  final double fraction;
  final double amplitude;
  final double waveLength;
  final double thickness;
  final Color fill;
  final Color track;
  final ValueListenable<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    final double r = thickness / 2;
    final double cy = size.height / 2;
    final double x0 = r;
    final double x1 = size.width - r;
    if (x1 <= x0) return;
    final double xf = x0 + (x1 - x0) * fraction.clamp(0.0, 1.0);
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    // Unplayed part: a flat line.
    if (x1 > xf) {
      canvas.drawLine(Offset(xf, cy), Offset(x1, cy), line..color = track);
    }
    // Played part: the wave (flat while its amplitude is 0).
    final Path p = Path()..moveTo(x0, cy);
    if (amplitude <= 0.01) {
      p.lineTo(xf, cy);
    } else {
      final double k = 2 * math.pi / waveLength;
      final double shift = phase.value * 2 * math.pi;
      for (double x = x0; x <= xf; x += 1.5) {
        p.lineTo(x, cy + amplitude * math.sin((x - x0) * k - shift));
      }
      p.lineTo(xf, cy + amplitude * math.sin((xf - x0) * k - shift));
    }
    canvas.drawPath(p, line..color = fill);
  }

  @override
  bool shouldRepaint(SeekWavePainter old) =>
      old.fraction != fraction ||
      old.amplitude != amplitude ||
      old.waveLength != waveLength ||
      old.thickness != thickness ||
      old.fill != fill ||
      old.track != track ||
      old.phase != phase;
}
