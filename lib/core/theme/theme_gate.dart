import 'package:flutter/material.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';

/// Whether the light (day) theme is offered in this build.
///
/// Off for now (owner, 1.1.1): light mode still has too many rough spots, so
/// the app is dark everywhere, the Theme tile (System / Light / Dark) is not
/// shown and a saved Light or System choice is ignored. The light theme code
/// stays in the app for when it is finished.
const bool kLightThemeEnabled = false;

/// The ThemeMode the app runs in for the saved [mode], respecting
/// [kLightThemeEnabled].
ThemeMode effectiveThemeMode(AppThemeMode mode) {
  if (!kLightThemeEnabled) return ThemeMode.dark;
  return switch (mode) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  };
}
