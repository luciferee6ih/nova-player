import 'package:nova_player/core/theme/nova_ink.dart';
import 'package:nova_player/core/perf/live_blur.dart';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/ui/android/widgets/premium_section.dart';

class AppBottomSheetContainer extends ConsumerWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final bool showDragHandle;
  final bool useBlurBG;
  final bool? overrideUseBlur;

  /// Sheets opened over the (always dark) player and its tools, whose
  /// contents are drawn in white: keep the dark face in light mode too.
  final bool alwaysDark;

  const AppBottomSheetContainer({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
    this.height,
    this.showDragHandle = true,
    this.useBlurBG = false,
    this.overrideUseBlur,
    this.alwaysDark = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    // Either "Always Blur Sheets" or "Disable Blur Effects" is shown to the
    // user in settings at a time, depending on Dynamic Theming:
    // - When Dynamic Theming is ON: blur follows `!disableBlur`.
    // - When Dynamic Theming is OFF: blur follows `alwaysBlurSheets`.
    final useBlur =
        (overrideUseBlur ?? settings.sheetShouldBlur) &&
        liveBlurAllowed(context, ref);

    // On a landscape phone/tablet a bottom sheet stretched edge-to-edge
    // reads as a wall of controls - cap the content's width and center it,
    // the same way the rest of the landscape work caps other panes rather
    // than letting them stretch just because the window is wide.
    final isLandscape = Responsive.isLandscape(MediaQuery.sizeOf(context));
    final constrainedChild = isLandscape
        ? Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: child,
            ),
          )
        : child;

    final sheetBody = Container(
      height: height,
      decoration: BoxDecoration(
        // Light theme: a white face (frosted when blurring), whatever the
        // pure-black option says, so the dark ink on it stays readable.
        color: NovaInk.isLight && !alwaysDark
            ? (useBlur ? const Color(0xB8FFFFFF) : NovaInk.card)
            : useBlur
            ? const Color.fromARGB(50, 0, 0, 0)
            : settings.darkTheme
            ? const Color.fromARGB(255, 0, 0, 0)
            // Was 0xFF161613, a rogue shade matching neither of the
            // theme's own two canonical near-black colors
            // (theme_provider.dart) - use the same 0xFF1E1E1E every
            // other non-OLED sheet/dialog in the app already uses, so
            // this widely-shared sheet shell (11+ call sites) is
            // visually consistent with the rest.
            : NovaInk.card,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(30),
        ),
      ),
      padding: padding,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDragHandle) ...[
              const SizedBox(height: 5),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: alwaysDark ? Colors.white24 : NovaInk.fg24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (height != null)
              Expanded(child: constrainedChild)
            else
              constrainedChild,
          ],
        ),
      ),
    );

    // BackdropFilter forces an offscreen saveLayer/composite pass every
    // frame regardless of the blur sigma, so it must be skipped entirely
    // (not just given sigma 0) when blur is disabled — otherwise every
    // bottom sheet in the app pays the full blur cost for no visual effect.
    Widget content = ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(30),
        topRight: Radius.circular(30),
      ),
      child: useBlur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: sheetBody,
            )
          : sheetBody,
    );

    if (useBlur) {
      return PremiumSection(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(30),
        ),
        useBlur: true,
        forceBlur: true,
        useExpanded: false,
        useCenter: false,
        child: content,
      );
    }
    return content;
  }
}
