import 'package:flutter/material.dart';

import 'glass_tokens.dart';

/// App-wide iOS 26 Liquid Glass look for the stock Material controls the
/// app already uses everywhere (switches, sheets, dialogs, menus, chips,
/// segmented buttons, text fields), so every screen gets it without each
/// one being rewritten: capsule shapes, large continuous corners, green
/// selections, white switch thumbs and translucent dark surfaces.
ThemeData liquidGlassTheme(ThemeData base) {
  final bool light = base.brightness == Brightness.light;
  final Color surface = light
      ? const Color(0xFFF7F7F9).withValues(alpha: 0.97)
      : const Color(0xFF1C1C1E).withValues(alpha: 0.97);
  final Color onSurface = light ? const Color(0xFF111113) : Colors.white;
  final Color hairline = (light ? Colors.black : Colors.white).withValues(
    alpha: light ? 0.08 : 0.10,
  );
  const capsule = StadiumBorder();
  return base.copyWith(
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled)
            ? Colors.white.withValues(alpha: 0.5)
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? GlassTokens.accent.withValues(
                alpha: s.contains(WidgetState.disabled) ? 0.35 : 1,
              )
            : (light ? Colors.black : Colors.white).withValues(
                alpha: light ? 0.10 : 0.16,
              ),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(null),
      overlayColor: WidgetStatePropertyAll(
        GlassTokens.accent.withValues(alpha: 0.10),
      ),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: surface,
      modalBackgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      showDragHandle: base.bottomSheetTheme.showDragHandle,
      dragHandleColor: onSurface.withValues(alpha: 0.28),
      dragHandleSize: const Size(36, 5),
      shape: const RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(GlassTokens.radiusSheet),
        ),
      ),
      modalBarrierColor: Colors.black.withValues(alpha: 0.4),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(30),
        side: BorderSide(color: hairline),
      ),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(GlassTokens.radiusControl),
        side: BorderSide(color: hairline),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: capsule,
      selectedColor: GlassTokens.accent.withValues(alpha: 0.16),
      checkmarkColor: GlassTokens.accent,
      side: BorderSide(color: hairline),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(capsule),
        side: WidgetStatePropertyAll(BorderSide(color: hairline)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? GlassTokens.accent.withValues(alpha: 0.18)
              : null,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? GlassTokens.accent : null,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(capsule),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? GlassTokens.accent.withValues(alpha: 0.3)
              : GlassTokens.accent,
        ),
        foregroundColor: const WidgetStatePropertyAll(Colors.black),
      ),
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      style: ButtonStyle(shape: WidgetStatePropertyAll(capsule)),
    ),
    textButtonTheme: const TextButtonThemeData(
      style: ButtonStyle(shape: WidgetStatePropertyAll(capsule)),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GlassTokens.radiusControl),
        borderSide: BorderSide(color: hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GlassTokens.radiusControl),
        borderSide: const BorderSide(color: GlassTokens.accent, width: 1.4),
      ),
    ),
    progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
      color: GlassTokens.accent,
    ),
    textSelectionTheme: base.textSelectionTheme.copyWith(
      cursorColor: GlassTokens.accent,
      selectionHandleColor: GlassTokens.accent,
      selectionColor: GlassTokens.accent.withValues(alpha: 0.3),
    ),
  );
}
