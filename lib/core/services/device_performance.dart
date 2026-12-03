import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Whether this phone is a slower one, so effects that read the screen
/// behind them (live backdrop blur, the glass lens) are replaced by their
/// still, cheap forms on Auto (Settings > Appearance > Glass can still opt
/// in to Frosted / Lens).
///
/// The decision needs positive evidence of a fast phone; when anything is
/// unknown it says "slow". Inputs, read once at startup:
/// * the kernel's memory total and the fastest core's top clock (Dart,
///   /proc and /sys);
/// * from Android: the low-RAM flag, total memory, and the chip's name
///   (Build.SOC_MODEL on Android 12+, else Build.HARDWARE / BOARD), checked
///   against the mid- and low-tier chip families whose GPUs (Mali-G52/G57,
///   Adreno 6xx low tier, PowerVR) cannot keep a full-screen backdrop blur at
///   60 fps: MediaTek Helio and Dimensity 700-810, Snapdragon 4xx/6xx,
///   Unisoc, Exynos 850/9611/7xxx.
///
/// A Redmi 12 (Helio G88 = MT6769, Mali-G52 MC2, 2.0 GHz) is slow on every
/// one of these signals.
///
/// After startup a frame-time check (see [JankWatch]) can still mark the
/// phone slow if real frames keep missing their budget; it never marks a
/// phone fast. Listen to [lowEndListenable] for that change.
abstract final class DevicePerformance {
  static final ValueNotifier<bool> _lowEnd = ValueNotifier(false);
  static bool _initialized = false;

  /// Why the phone was classed the way it was (shown in About > Developer).
  static String reason = 'not checked';

  /// Slow phone (or unknown): no live blur on Auto.
  static bool get isLowEnd => debugLowEndOverride ?? _lowEnd.value;

  /// Changes when the runtime frame check marks the phone slow.
  static ValueListenable<bool> get lowEndListenable => _lowEnd;

  /// Tests: force the class.
  @visibleForTesting
  static bool? debugLowEndOverride;

  /// Fastest core clock below this counts as slow (kHz).
  static const int slowCpuKhz = 2400000;

  /// Memory below this counts as slow (kB). 6 GB phones report ~5.4 GB.
  static const int lowMemKb = 5 * 1024 * 1024;

  static const MethodChannel _channel = MethodChannel(
    'com.theluciferee.novaplayer/perf',
  );

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    if (!Platform.isAndroid) {
      reason = 'desktop';
      return;
    }
    try {
      final results = await Future.wait<Object?>([
        _memTotalKb(),
        _maxCpuKhz(),
        _nativeInfo(),
      ]);
      final native = results[2] as Map<Object?, Object?>?;
      final int? nativeMemKb = (native?['totalMemBytes'] as num?) == null
          ? null
          : ((native!['totalMemBytes'] as num) / 1024).round();
      final verdict = classifyWithReason(
        memTotalKb: (results[0] as int?) ?? nativeMemKb,
        maxCpuKhz: results[1] as int?,
        cores: Platform.numberOfProcessors,
        lowRamDevice: native?['lowRamDevice'] == true,
        chip: [
          native?['socModel'],
          native?['hardware'],
          native?['board'],
        ].whereType<String>().join(' '),
      );
      _lowEnd.value = verdict.$1;
      reason = verdict.$2;
    } catch (_) {
      // Unknown: treat as slow.
      _lowEnd.value = true;
      reason = 'unknown (error)';
    }
  }

  /// Marks the phone slow from measured frames (never the other way).
  static void markSlowAtRuntime(String why) {
    if (_lowEnd.value) return;
    reason = 'frames: $why';
    _lowEnd.value = true;
  }

  /// The decision on its own, for tests.
  static bool classify({
    int? memTotalKb,
    int? maxCpuKhz,
    required int cores,
    bool lowRamDevice = false,
    String? chip,
  }) => classifyWithReason(
    memTotalKb: memTotalKb,
    maxCpuKhz: maxCpuKhz,
    cores: cores,
    lowRamDevice: lowRamDevice,
    chip: chip,
  ).$1;

  /// Mid- and low-tier chip families (lower case, matched anywhere in the
  /// SoC model / hardware / board names).
  static final List<RegExp> slowChips = [
    RegExp(r'mt67\d\d'), // Helio P/G (G88 = MT6769), older Helio X
    RegExp(r'mt68(1[0-9]|3[0-9]|5[0-3])'), // Dimensity 700-810
    RegExp(r'mt876[0-9]'), // Helio, TV chips
    RegExp(r'helio'),
    RegExp(r'\bsm[46]\d{3}'), // Snapdragon 4xx / 6xx (SM6225, SM4350...)
    RegExp(r'\bsdm[46]\d\d'), // Snapdragon 439/450/632/660...
    RegExp(r'\bmsm89\d\d'), // Snapdragon 4xx (old naming)
    RegExp(r'\b(ums|sc98|t6[01]\d|t7\d\d|t8\d\d|unisoc|spreadtrum)'),
    RegExp(r'exynos ?(850|9611|7\d{3})'),
    RegExp(r'\bs5e(3830|9611|7\d{3})'),
  ];

  static (bool, String) classifyWithReason({
    int? memTotalKb,
    int? maxCpuKhz,
    required int cores,
    bool lowRamDevice = false,
    String? chip,
  }) {
    if (lowRamDevice) return (true, 'low-RAM device');
    final String name = (chip ?? '').toLowerCase();
    for (final re in slowChips) {
      final m = re.firstMatch(name);
      if (m != null) return (true, 'chip ${m.group(0)}');
    }
    if (memTotalKb != null && memTotalKb < lowMemKb) {
      return (true, 'memory ${memTotalKb ~/ 1024} MB');
    }
    if (maxCpuKhz != null && maxCpuKhz < slowCpuKhz) {
      return (true, 'cpu ${maxCpuKhz ~/ 1000} MHz');
    }
    if (memTotalKb == null && maxCpuKhz == null) {
      return cores < 6
          ? (true, 'unknown, $cores cores')
          : (name.isEmpty
                ? (true, 'unknown')
                : (false, 'unknown numbers, chip $name'));
    }
    // One number missing: unsure, so slow.
    if (maxCpuKhz == null) return (true, 'cpu clock unknown');
    return (
      false,
      'cpu ${maxCpuKhz ~/ 1000} MHz, ${(memTotalKb ?? 0) ~/ 1024} MB',
    );
  }

  static Future<Map<Object?, Object?>?> _nativeInfo() async {
    try {
      return await _channel
          .invokeMethod<Map<Object?, Object?>>('deviceClass')
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return null;
    }
  }

  static Future<int?> _memTotalKb() async {
    try {
      final lines = await File('/proc/meminfo').readAsLines();
      for (final line in lines) {
        if (line.startsWith('MemTotal:')) {
          return int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), ''));
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<int?> _maxCpuKhz() async {
    int? best;
    for (int i = 0; i < Platform.numberOfProcessors && i < 16; i++) {
      try {
        final f = File(
          '/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_max_freq',
        );
        final v = int.tryParse((await f.readAsString()).trim());
        if (v != null && (best == null || v > best)) best = v;
      } catch (_) {}
    }
    return best;
  }
}

/// Watches real frame times for the first minutes of use and marks the
/// phone slow (see [DevicePerformance.markSlowAtRuntime]) when, in two
/// windows of 90 drawn frames, more than a quarter of the frames took longer
/// than 1.5x the display's frame budget on the raster or UI thread.
///
/// Costs nothing per frame beyond a few comparisons; stops itself after it
/// decided or after 3600 frames.
class JankWatch {
  JankWatch._();

  static JankWatch? _instance;

  static void start() {
    if (_instance != null || DevicePerformance.isLowEnd) return;
    if (!Platform.isAndroid) return;
    final w = _instance = JankWatch._();
    SchedulerBinding.instance.addTimingsCallback(w._onTimings);
  }

  int _seen = 0;
  int _window = 0;
  int _slowInWindow = 0;
  int _badWindows = 0;

  /// Window size and limits, exposed for tests.
  static const int windowFrames = 90;
  static const int maxFrames = 3600;
  static const int skipFrames = 120;

  static double budgetMs() {
    double hz = 60;
    try {
      final views = ui.PlatformDispatcher.instance.views;
      if (views.isNotEmpty) hz = views.first.display.refreshRate;
    } catch (_) {}
    if (hz < 30 || hz > 240) hz = 60;
    return 1000 / hz;
  }

  /// One window's verdict, for tests.
  static bool windowIsJanky(
    List<(double ui, double raster)> frames,
    double budget,
  ) {
    final limit = budget * 1.5;
    final slow = frames.where((f) => f.$1 > limit || f.$2 > limit).length;
    return slow * 4 > frames.length;
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    final double limit = budgetMs() * 1.5;
    for (final t in timings) {
      _seen++;
      // Startup frames (first layouts, image decodes) are not the
      // phone's steady state.
      if (_seen <= skipFrames) continue;
      _window++;
      final double build = t.buildDuration.inMicroseconds / 1000;
      final double raster = t.rasterDuration.inMicroseconds / 1000;
      if (build > limit || raster > limit) _slowInWindow++;
      if (_window >= windowFrames) {
        if (_slowInWindow * 4 > _window) {
          _badWindows++;
        } else if (_badWindows > 0) {
          _badWindows--;
        }
        _window = 0;
        _slowInWindow = 0;
        if (_badWindows >= 2) {
          DevicePerformance.markSlowAtRuntime(
            'over ${limit.toStringAsFixed(0)} ms in >25% of frames',
          );
          _stop();
          return;
        }
      }
    }
    if (_seen >= maxFrames) _stop();
  }

  void _stop() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }
}
