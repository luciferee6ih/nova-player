enum DigitStyle { latin, persian }

const String _ltrIsolate = '\u2066';
const String _popDirectionalIsolate = '\u2069';

String toPersianDigits(String s) {
  if (s.isEmpty) {
    return s;
  }

  final buffer = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final code = s.codeUnitAt(i);
    if (code >= 0x0030 && code <= 0x0039) {
      // ASCII '0'..'9' -> Persian '۰'..'۹' (U+06F0..U+06F9)
      buffer.writeCharCode(0x06F0 + (code - 0x0030));
    } else if (code >= 0x0660 && code <= 0x0669) {
      // Arabic-Indic '٠'..'٩' -> Persian '۰'..'۹'
      buffer.writeCharCode(0x06F0 + (code - 0x0660));
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}

String toLatinDigits(String s) {
  if (s.isEmpty) {
    return s;
  }

  final buffer = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final code = s.codeUnitAt(i);
    if (code >= 0x06F0 && code <= 0x06F9) {
      // Persian '۰'..'۹' -> ASCII '0'..'9'
      buffer.writeCharCode(0x0030 + (code - 0x06F0));
    } else if (code >= 0x0660 && code <= 0x0669) {
      // Arabic-Indic '٠'..'٩' -> ASCII '0'..'9'
      buffer.writeCharCode(0x0030 + (code - 0x0660));
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}

String _formatPlainClock(Duration d, {required bool forceHours}) {
  final safe = d.isNegative ? Duration.zero : d;
  final totalSeconds = safe.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  final ss = seconds.toString().padLeft(2, '0');
  if (forceHours || hours > 0) {
    final mm = minutes.toString().padLeft(2, '0');
    return '$hours:$mm:$ss';
  }
  return '$minutes:$ss';
}

String formatTrackTime(
  Duration d, {
  DigitStyle digits = DigitStyle.latin,
  bool forceHours = false,
}) {
  final plain = _formatPlainClock(d, forceHours: forceHours);
  if (digits == DigitStyle.latin) {
    return plain;
  }
  return '$_ltrIsolate${toPersianDigits(plain)}$_popDirectionalIsolate';
}

String formatRemaining(
  Duration position,
  Duration total, {
  DigitStyle digits = DigitStyle.latin,
}) {
  final rawRemaining = total - position;
  final remaining =
      rawRemaining.isNegative ? Duration.zero : rawRemaining;
  final plain = '-${_formatPlainClock(remaining, forceHours: false)}';
  if (digits == DigitStyle.latin) {
    return plain;
  }
  return '$_ltrIsolate${toPersianDigits(plain)}$_popDirectionalIsolate';
}

String formatLongDuration(Duration d, {required bool persian}) {
  final safe = d.isNegative ? Duration.zero : d;
  final totalSeconds = safe.inSeconds;

  if (totalSeconds < 60) {
    if (persian) {
      return '${toPersianDigits('$totalSeconds')} ثانیه';
    }
    return '$totalSeconds sec';
  }

  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;

  if (persian) {
    if (hours > 0 && minutes > 0) {
      return '${toPersianDigits('$hours')} ساعت و ${toPersianDigits('$minutes')} دقیقه';
    }
    if (hours > 0) {
      return '${toPersianDigits('$hours')} ساعت';
    }
    return '${toPersianDigits('$minutes')} دقیقه';
  }

  if (hours > 0 && minutes > 0) {
    return '$hours hr $minutes min';
  }
  if (hours > 0) {
    return '$hours hr';
  }
  return '$minutes min';
}

/// A whole-minute total ("1 hr 5 min" / "۱ ساعت و ۵ دقیقه"), or null for a
/// non-Persian locale so the caller keeps its own localized string.
String? persianTotalMinutes(int totalMinutes, String localeName) {
  if (!localeName.startsWith('fa')) return null;
  if (totalMinutes <= 0) return '${toPersianDigits('0')} دقیقه';
  return formatLongDuration(Duration(minutes: totalMinutes), persian: true);
}

Duration clampPosition(Duration position, Duration total) {
  if (total <= Duration.zero || position <= Duration.zero) {
    return Duration.zero;
  }
  if (position >= total) {
    return total;
  }
  return position;
}

/// [plain] (a clock such as `3:07`) in the given digits; Persian is wrapped
/// in an LTR isolate so the minutes stay on the left inside RTL text.
String localizeClock(String plain, DigitStyle digits) {
  if (digits == DigitStyle.latin) return plain;
  return '$_ltrIsolate${toPersianDigits(plain)}$_popDirectionalIsolate';
}

/// [s] without bidi isolate marks, for widgets that lay out one glyph per
/// character in an LTR box already.
String stripBidiIsolates(String s) =>
    s.replaceAll(RegExp('[\u2066\u2067\u2068\u2069]'), '');

/// A whole number in the given digits (no isolate: plain numbers do not
/// reorder in RTL text).
String localizeNumber(int n, DigitStyle digits) =>
    digits == DigitStyle.persian ? toPersianDigits('$n') : '$n';
