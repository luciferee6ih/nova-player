import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show BuildContext, Localizations;

import 'duration_format.dart';

export 'duration_format.dart' show DigitStyle;

class UiUtils {
  static bool get isAndroid => Platform.isAndroid;
  static bool get isLinux => Platform.isLinux;

  /// Mouse-and-window platforms. Desktop-only behaviour keys off this.
  static bool get isDesktop =>
      debugIsDesktopOverride ??
      (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  /// Lets widget tests (which run on a desktop host) render the phone UI.
  @visibleForTesting
  static bool? debugIsDesktopOverride;

  /// Desktop's redesign corners; other platforms keep [other].
  static double artCorner(double other) => isDesktop ? 5 : other;
  static double cardCorner(double other) => isDesktop ? 10 : other;

  /// Returns a scaling factor for UI components.
  /// Android gets a smaller scale (0.85) to fit more content.
  static double get scale => isAndroid ? 0.85 : 1.0;

  /// Scales a value based on the platform.
  static double s(double value) => value * scale;

  /// Scales text size.
  static double ts(double value) => value * scale;

  /// Returns a smaller spacing for Android.
  static double spacing(double value) => isAndroid ? value * 0.7 : value;

  /// A track clock (`03:07`, `1:02:03`). With [DigitStyle.persian] the
  /// digits are Persian and the clock sits in an LTR isolate, so minutes
  /// stay before seconds inside RTL text.
  static String formatPlaybackDuration(
    Duration duration, {
    bool showHours = false,
    DigitStyle digits = DigitStyle.latin,
  }) {
    final safeDuration = duration.isNegative ? Duration.zero : duration;
    final seconds = (safeDuration.inSeconds % 60).toString().padLeft(2, '0');
    final minutes = (safeDuration.inMinutes % 60).toString().padLeft(2, '0');
    final plain = showHours || safeDuration.inHours > 0
        ? '${safeDuration.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
    return localizeClock(plain, digits);
  }

  /// Persian digits when the app runs in Persian, Latin otherwise.
  static DigitStyle digitsOf(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'fa'
      ? DigitStyle.persian
      : DigitStyle.latin;

  /// Persian digits for a Persian `AppLocalizations.localeName`.
  static DigitStyle digitsOfLocale(String localeName) =>
      localeName.startsWith('fa') ? DigitStyle.persian : DigitStyle.latin;

  /// [UiUtils.formatPlaybackDuration] in the digits of [context]'s locale.
  static String clock(
    BuildContext context,
    Duration duration, {
    bool showHours = false,
  }) => formatPlaybackDuration(
    duration,
    showHours: showHours,
    digits: digitsOf(context),
  );
}

extension UiScalingExtension on num {
  double get s => UiUtils.s(toDouble());
  double get ts => UiUtils.ts(toDouble());
  double get sp => UiUtils.spacing(toDouble());
}
