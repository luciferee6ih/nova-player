import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/theme/app_icons.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/l10n/app_localizations.dart';

/// NOVA v2 green (the BitChord / Spotify accent).
const Color kNovaGreen = Color(0xFF1ED760);

/// Solid near-black of the pill.
const Color kPillSurface = Color(0xFF121212);

/// Sizes of the pill bar, shared with the shell so the mini player rests
/// exactly above it and its hide slide clears it.
abstract final class PillNavbarMetrics {
  static const double horizontalMargin = 16;
  static const double gap = 10;
  static const double topPadding = 2;

  static double barHeight({required bool compact}) => compact ? 52 : 62;

  static double bottomMargin({required bool compact}) => compact ? 8 : 14;

  static double totalHeight({
    required bool compact,
    required double systemBottom,
  }) =>
      topPadding +
      barHeight(compact: compact) +
      bottomMargin(compact: compact) +
      systemBottom;
}

/// One tab of the pill: an SVG asset or an icon.
@immutable
class PillTab {
  const PillTab({required this.label, this.svg, this.icon})
    : assert(svg != null || icon != null);
  final String label;
  final String? svg;
  final IconData? icon;
}

/// The v2 bottom bar: a dark rounded pill (BitChord style) holding Home,
/// Songs, Library and Client, the selected one green on a faint green
/// capsule, with a round Search button beside it.
///
/// Deliberately cheap: no blur, no shader, one shadow. A tab change only
/// recolors two tabs (AnimatedContainer / color tween), and with Reduce
/// effects or system animations off it switches instantly.
/// Right-to-left layouts mirror it on their own (a plain Row).
class PillNavbar extends StatelessWidget {
  const PillNavbar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onSearch,
    this.reduceEffects = false,
  });

  static const int tabCount = 4;

  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  final bool reduceEffects;

  static List<PillTab> tabsOf(AppLocalizations l10n) => [
    PillTab(label: l10n.navHome, svg: AppIcons.home),
    PillTab(label: l10n.songs, svg: AppIcons.songs),
    PillTab(label: l10n.navLibrary, svg: AppIcons.library),
    PillTab(label: l10n.navClient, icon: LucideIcons.radioTower),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bool compact = Responsive.isShort(MediaQuery.sizeOf(context));
    final double barHeight = PillNavbarMetrics.barHeight(compact: compact);
    final double systemBottom = MediaQuery.paddingOf(context).bottom;
    final bool instant = reduceEffects || Motion.reducedOf(context);
    final tabs = tabsOf(l10n);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        PillNavbarMetrics.horizontalMargin,
        PillNavbarMetrics.topPadding,
        PillNavbarMetrics.horizontalMargin,
        PillNavbarMetrics.bottomMargin(compact: compact) + systemBottom,
      ),
      child: SizedBox(
        height: barHeight,
        child: Row(
          children: [
            Expanded(
              child: _PillSurface(
                circle: false,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Row(
                    children: [
                      for (int i = 0; i < tabs.length; i++)
                        Expanded(
                          child: _PillTabButton(
                            key: ValueKey('pill_nav_tab_$i'),
                            tab: tabs[i],
                            selected: i == currentIndex,
                            compact: compact,
                            instant: instant,
                            onTap: () {
                              AppHaptics.tick();
                              onTap(i);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: PillNavbarMetrics.gap),
            SizedBox.square(
              dimension: barHeight,
              child: _PillSurface(
                circle: true,
                child: Semantics(
                  button: true,
                  label: l10n.search,
                  child: InkWell(
                    key: const ValueKey('pill_nav_search'),
                    customBorder: const CircleBorder(),
                    onTap: () {
                      AppHaptics.tick();
                      onSearch();
                    },
                    child: Center(
                      child: Icon(
                        LucideIcons.search,
                        size: compact ? 20 : 23,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillSurface extends StatelessWidget {
  const _PillSurface({required this.circle, required this.child});

  final bool circle;
  final Widget child;

  static const BorderSide _rim = BorderSide(color: Color(0x17FFFFFF));

  @override
  Widget build(BuildContext context) {
    final ShapeBorder shape = circle
        ? const CircleBorder(side: _rim)
        : const StadiumBorder(side: _rim);
    // One soft drop shadow drawn by the box (not a Material elevation),
    // then the solid pill.
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: kPillSurface.withValues(alpha: 0.97),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class _PillTabButton extends StatelessWidget {
  const _PillTabButton({
    super.key,
    required this.tab,
    required this.selected,
    required this.compact,
    required this.instant,
    required this.onTap,
  });

  final PillTab tab;
  final bool selected;
  final bool compact;
  final bool instant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = selected
        ? kNovaGreen
        : Colors.white.withValues(alpha: 0.62);
    final double iconSize = compact ? 19 : 22;
    final Duration duration = instant
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final Widget icon = tab.svg != null
        ? SvgPicture.asset(
            tab.svg!,
            width: iconSize,
            height: iconSize,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          )
        : Icon(tab.icon, size: iconSize, color: color);
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: selected
                ? kNovaGreen.withValues(alpha: 0.14)
                : Colors.transparent,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              if (!compact) const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    textStyle: const TextStyle(inherit: false),
                    color: color,
                    fontSize: compact ? 10.5 : 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
