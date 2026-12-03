import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where music is playing now (the player's output-device button).
enum AudioRouteKind {
  speaker,
  wired,
  usb,
  bluetooth,
  bluetoothSpeaker,
  car,
  hdmi,
  cast,
  hearingAid,
  dock;

  static AudioRouteKind fromName(Object? name) => AudioRouteKind.values
      .firstWhere((k) => k.name == name, orElse: () => AudioRouteKind.speaker);
}

@immutable
class AudioRoute {
  const AudioRoute(this.kind, [this.name]);

  static const AudioRoute phone = AudioRoute(AudioRouteKind.speaker);

  final AudioRouteKind kind;

  /// The device's own name (Bluetooth headphones, car, cast device), when
  /// Android gives one.
  final String? name;

  factory AudioRoute.fromMap(Object? raw) {
    if (raw is! Map) return phone;
    final Object? n = raw['name'];
    return AudioRoute(
      AudioRouteKind.fromName(raw['kind']),
      n is String && n.trim().isNotEmpty ? n.trim() : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AudioRoute && other.kind == kind && other.name == name;

  @override
  int get hashCode => Object.hash(kind, name);

  @override
  String toString() => 'AudioRoute($kind, $name)';
}

/// The phone's media (STREAM_MUSIC) volume as steps.
@immutable
class MediaVolume {
  const MediaVolume(this.current, this.max);

  final int current;
  final int max;

  double get fraction => max <= 0 ? 0 : (current / max).clamp(0.0, 1.0);

  factory MediaVolume.fromMap(Object? raw) {
    if (raw is! Map) return const MediaVolume(0, 15);
    final int max = (raw['max'] as num?)?.toInt() ?? 15;
    final int cur = (raw['current'] as num?)?.toInt() ?? 0;
    return MediaVolume(cur.clamp(0, max <= 0 ? 0 : max), max);
  }

  @override
  bool operator ==(Object other) =>
      other is MediaVolume && other.current == current && other.max == max;

  @override
  int get hashCode => Object.hash(current, max);
}

/// Live audio route and media volume from Android (AudioRouteObserver.kt).
///
/// Listens only while something shows them ([acquire] / [release], counted),
/// so no receivers run while the player is closed.
class AudioRouteService {
  AudioRouteService._();

  static final AudioRouteService instance = AudioRouteService._();

  static const MethodChannel channel = MethodChannel(
    'com.theluciferee.novaplayer/audio_route',
  );

  /// Tests (and desktop) can turn the native side off.
  @visibleForTesting
  static bool Function() supported = () => Platform.isAndroid;

  final ValueNotifier<AudioRoute> route = ValueNotifier(AudioRoute.phone);
  final ValueNotifier<MediaVolume?> volume = ValueNotifier(null);

  int _users = 0;
  bool _handlerSet = false;

  /// The last value set from the slider, so the observer's echo of our own
  /// change doesn't fight a drag in progress.
  int? _pendingSet;
  Timer? _setThrottle;
  int? _queuedIndex;

  void _ensureHandler() {
    if (_handlerSet) return;
    _handlerSet = true;
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onRoute':
          route.value = AudioRoute.fromMap(call.arguments);
        case 'onVolume':
          final MediaVolume v = MediaVolume.fromMap(call.arguments);
          if (_pendingSet != null && _setThrottle != null) {
            // Our own change echoing back mid-drag: keep the finger's value.
            return null;
          }
          volume.value = v;
      }
      return null;
    });
  }

  /// Start listening (first user) and read the current values.
  Future<void> acquire() async {
    if (!supported()) return;
    _ensureHandler();
    _users++;
    if (_users > 1) return;
    try {
      final results = await Future.wait([
        channel.invokeMethod<Object?>('getRoute'),
        channel.invokeMethod<Object?>('getVolume'),
      ]);
      route.value = AudioRoute.fromMap(results[0]);
      volume.value = MediaVolume.fromMap(results[1]);
      await channel.invokeMethod<void>('listen');
    } catch (_) {}
  }

  Future<void> release() async {
    if (!supported() || _users == 0) return;
    _users--;
    if (_users > 0) return;
    try {
      await channel.invokeMethod<void>('cancel');
    } catch (_) {}
  }

  /// Sets the media volume to [fraction] of its range (rounded to a step).
  /// Shown at once; sent to Android at most every 40 ms while dragging.
  void setFraction(double fraction) {
    final MediaVolume? v = volume.value;
    final int max = v?.max ?? 15;
    final int index = (fraction.clamp(0.0, 1.0) * max).round();
    setIndex(index);
  }

  void setIndex(int index) {
    final MediaVolume? v = volume.value;
    final int max = v?.max ?? 15;
    final int i = index.clamp(0, max);
    if (v?.current != i) volume.value = MediaVolume(i, max);
    _queuedIndex = i;
    if (_setThrottle != null) return;
    _flush();
    _setThrottle = Timer(const Duration(milliseconds: 40), () {
      _setThrottle = null;
      if (_queuedIndex != null && _queuedIndex != _pendingSet) _flush();
      _pendingSet = null;
    });
  }

  void _flush() {
    final int? i = _queuedIndex;
    _queuedIndex = null;
    if (i == null) return;
    _pendingSet = i;
    if (!supported()) return;
    unawaited(
      channel.invokeMethod<Object?>('setVolume', i).catchError((_) => null),
    );
  }

  @visibleForTesting
  void resetForTest() {
    _users = 0;
    _handlerSet = false;
    _pendingSet = null;
    _queuedIndex = null;
    _setThrottle?.cancel();
    _setThrottle = null;
    route.value = AudioRoute.phone;
    volume.value = null;
  }
}
