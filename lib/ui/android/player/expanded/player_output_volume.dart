// The Immersive player's volume row and output-device button (1.1.1).
//
// Volume is the phone's media volume (STREAM_MUSIC), not NOVA's own gain:
// read when the player shows, kept live while the hardware keys (or anything
// else) change it, and set while dragging. The output button shows where
// music is going now (speaker, wired, USB-C, Bluetooth headphones / speaker,
// car, HDMI, cast) and opens Android's output switcher.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/core/services/audio/audio_route_service.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/l10n/app_localizations.dart';

/// Icon for an output route.
IconData audioRouteIcon(AudioRouteKind kind) => switch (kind) {
  AudioRouteKind.speaker => LucideIcons.smartphone,
  AudioRouteKind.wired => LucideIcons.headphones,
  AudioRouteKind.usb => LucideIcons.usb,
  AudioRouteKind.bluetooth => LucideIcons.headphones,
  AudioRouteKind.bluetoothSpeaker => LucideIcons.speaker,
  AudioRouteKind.car => LucideIcons.car,
  AudioRouteKind.hdmi => LucideIcons.monitorSpeaker,
  AudioRouteKind.cast => LucideIcons.cast,
  AudioRouteKind.hearingAid => LucideIcons.ear,
  AudioRouteKind.dock => LucideIcons.speaker,
};

/// Label for an output route: the device's own name when Android gives one
/// (Bluetooth, car, cast), otherwise the kind.
String audioRouteLabel(AppLocalizations l10n, AudioRoute route) {
  final String kind = switch (route.kind) {
    AudioRouteKind.speaker => l10n.outputPhone,
    AudioRouteKind.wired => l10n.outputWired,
    AudioRouteKind.usb => l10n.outputUsb,
    AudioRouteKind.bluetooth => l10n.outputBluetooth,
    AudioRouteKind.bluetoothSpeaker => l10n.outputBluetoothSpeaker,
    AudioRouteKind.car => l10n.outputCar,
    AudioRouteKind.hdmi => l10n.outputHdmi,
    AudioRouteKind.cast => l10n.outputCast,
    AudioRouteKind.hearingAid => l10n.outputHearingAid,
    AudioRouteKind.dock => l10n.outputDock,
  };
  final String? name = route.name;
  return name ?? kind;
}

const MethodChannel _audioInfoChannel = MethodChannel(
  'com.theluciferee.novaplayer/audio_info',
);

/// Opens Android's media output picker (speaker, headphones, Bluetooth,
/// cast). Falls back to the Bluetooth settings on older phones.
Future<void> showSystemOutputSwitcher() async {
  try {
    await _audioInfoChannel.invokeMethod<void>('showOutputSwitcher');
  } catch (_) {}
}

/// Keeps [AudioRouteService] listening while mounted.
mixin _RouteListener<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    unawaited(AudioRouteService.instance.acquire());
  }

  @override
  void dispose() {
    unawaited(AudioRouteService.instance.release());
    super.dispose();
  }
}

/// The output-device pill: icon of the current route (and its name once it
/// is not the phone), cross-fading when the route changes.
class OutputDeviceButton extends StatefulWidget {
  const OutputDeviceButton({super.key, required this.ink, this.light = false});

  final Color ink;
  final bool light;

  @override
  State<OutputDeviceButton> createState() => _OutputDeviceButtonState();
}

class _OutputDeviceButtonState extends State<OutputDeviceButton>
    with _RouteListener {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<AudioRoute>(
      valueListenable: AudioRouteService.instance.route,
      builder: (context, route, _) {
        final String label = audioRouteLabel(l10n, route);
        final bool showName = route.kind != AudioRouteKind.speaker;
        return Tooltip(
          message: '${l10n.playerOutputDevice}: $label',
          child: GlassPressable(
            key: const ValueKey('immersive_output'),
            semanticLabel: '${l10n.playerOutputDevice}: $label',
            onTap: () {
              AppHaptics.light();
              unawaited(showSystemOutputSwitcher());
            },
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.center,
              child: Container(
                constraints: const BoxConstraints(minWidth: 76, maxWidth: 190),
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: (widget.light ? Colors.black : Colors.white)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.85, end: 1.0).animate(a),
                      child: child,
                    ),
                  ),
                  child: Row(
                    key: ValueKey(route),
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        audioRouteIcon(route.kind),
                        key: ValueKey('output_icon_${route.kind.name}'),
                        size: 20,
                        color: widget.ink,
                      ),
                      if (showName) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            label,
                            key: const ValueKey('output_label'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: widget.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The phone's media volume between a mute and a full-volume button: track,
/// fill and a round thumb that grows while held. Follows the reading
/// direction (fills from the right in Persian).
class MediaVolumeRow extends StatefulWidget {
  const MediaVolumeRow({
    super.key,
    required this.ink,
    required this.inkMuted,
    this.textDirection,
  });

  final Color ink;
  final Color inkMuted;

  /// Direction of the row (null: the reading direction). The Immersive
  /// player runs it left to right like its seek bar.
  final TextDirection? textDirection;

  @override
  State<MediaVolumeRow> createState() => _MediaVolumeRowState();
}

class _MediaVolumeRowState extends State<MediaVolumeRow> with _RouteListener {
  bool _dragging = false;

  AudioRouteService get _svc => AudioRouteService.instance;

  void _setFromPosition(Offset p, double width, TextDirection dir) {
    if (width <= 0) return;
    double f = (p.dx / width).clamp(0.0, 1.0);
    if (dir == TextDirection.rtl) f = 1 - f;
    final int before = _svc.volume.value?.current ?? -1;
    _svc.setFraction(f);
    if (_svc.volume.value?.current != before && _dragging) {
      AppHaptics.tick();
    }
  }

  void _setEnd(bool max) {
    AppHaptics.light();
    final MediaVolume? v = _svc.volume.value;
    _svc.setIndex(max ? (v?.max ?? 15) : 0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final TextDirection dir =
        widget.textDirection ?? Directionality.of(context);
    Widget endButton(Key key, IconData icon, String label, bool max) =>
        Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: () => _setEnd(max),
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: Icon(icon, size: 18, color: widget.inkMuted),
              ),
            ),
          ),
        );
    return ValueListenableBuilder<MediaVolume?>(
      valueListenable: _svc.volume,
      builder: (context, volume, _) {
        final double fraction = volume?.fraction ?? 0;
        return Semantics(
          slider: true,
          label: l10n.playerVolume,
          value: '${(fraction * 100).round()}%',
          increasedValue:
              '${(((volume?.current ?? 0) + 1) / (volume?.max ?? 15) * 100).clamp(0, 100).round()}%',
          decreasedValue:
              '${(((volume?.current ?? 0) - 1) / (volume?.max ?? 15) * 100).clamp(0, 100).round()}%',
          onIncrease: () => _svc.setIndex((volume?.current ?? 0) + 1),
          onDecrease: () => _svc.setIndex((volume?.current ?? 0) - 1),
          child: Directionality(
            textDirection: dir,
            child: Row(
              children: [
                endButton(
                  const ValueKey('immersive_volume_min'),
                  fraction <= 0 ? LucideIcons.volumeX : LucideIcons.volume,
                  l10n.playerVolumeMin,
                  false,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final double w = box.maxWidth;
                        return GestureDetector(
                          key: const ValueKey('immersive_volume'),
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) =>
                              _setFromPosition(d.localPosition, w, dir),
                          onHorizontalDragStart: (d) {
                            setState(() => _dragging = true);
                            _setFromPosition(d.localPosition, w, dir);
                          },
                          onHorizontalDragUpdate: (d) =>
                              _setFromPosition(d.localPosition, w, dir),
                          onHorizontalDragEnd: (_) =>
                              setState(() => _dragging = false),
                          onHorizontalDragCancel: () =>
                              setState(() => _dragging = false),
                          child: TweenAnimationBuilder<double>(
                            // Hardware-key steps glide; the finger is followed
                            // exactly.
                            tween: Tween(end: fraction),
                            duration: _dragging
                                ? Duration.zero
                                : const Duration(milliseconds: 160),
                            curve: Curves.easeOutCubic,
                            builder: (context, f, _) => CustomPaint(
                              size: Size.infinite,
                              painter: VolumeSliderPainter(
                                fraction: f,
                                active: _dragging,
                                fill: widget.ink,
                                track: widget.ink.withValues(alpha: 0.22),
                                rtl: dir == TextDirection.rtl,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                endButton(
                  const ValueKey('immersive_volume_max'),
                  LucideIcons.volume2,
                  l10n.playerVolumeMax,
                  true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Track, fill and round thumb. Public for tests.
class VolumeSliderPainter extends CustomPainter {
  VolumeSliderPainter({
    required this.fraction,
    required this.active,
    required this.fill,
    required this.track,
    this.rtl = false,
  });

  final double fraction;
  final bool active;
  final Color fill;
  final Color track;
  final bool rtl;

  /// Thumb radius at rest / held.
  static const double thumbRest = 7;
  static const double thumbActive = 9.5;

  /// The thumb's centre x for [fraction] in a bar [width] wide.
  static double thumbX(double fraction, double width, {bool rtl = false}) {
    const double r = thumbActive;
    final double usable = (width - 2 * r).clamp(0.0, double.infinity);
    final double x = r + usable * fraction.clamp(0.0, 1.0);
    return rtl ? width - x : x;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double h = active ? 6 : 4;
    final double cy = size.height / 2;
    final RRect rr = RRect.fromLTRBR(
      0,
      cy - h / 2,
      size.width,
      cy + h / 2,
      Radius.circular(h / 2),
    );
    canvas.drawRRect(rr, Paint()..color = track);
    final double tx = thumbX(fraction, size.width, rtl: rtl);
    final Rect fillRect = rtl
        ? Rect.fromLTRB(tx, cy - h / 2, size.width, cy + h / 2)
        : Rect.fromLTRB(0, cy - h / 2, tx, cy + h / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(fillRect, Radius.circular(h / 2)),
      Paint()..color = fill,
    );
    final double r = active ? thumbActive : thumbRest;
    // A soft contact shadow (one small blurred circle, cheap).
    canvas.drawCircle(
      Offset(tx, cy + 1),
      r + 1,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(Offset(tx, cy), r, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(VolumeSliderPainter old) =>
      old.fraction != fraction ||
      old.active != active ||
      old.fill != fill ||
      old.track != track ||
      old.rtl != rtl;
}
