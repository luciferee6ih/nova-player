import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/theme/app_icons.dart';
import 'package:nova_player/core/theme/nova_colors.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

export 'package:nova_player/core/theme/nova_colors.dart';

/// Sizes of the pill bar, shared with the shell so the mini player rests
/// exactly above it and its hide slide clears it. The Client bar uses the
/// same sizes, so switching bars never moves the mini player.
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

/// How the v2 bars are drawn: solid near-black, or glass (one backdrop
/// blur per bar, tinted near-black). Built from the user's bar
/// customisation by [PillBarLook.resolve].
@immutable
class PillBarLook {
  const PillBarLook({
    this.glass = false,
    this.blurSigma = 14,
    this.tintOpacity = 0.55,
    this.cornerRadius = 31,
    this.showLabels = true,
  });

  /// The solid bar with labels (Reduce effects, slower phones, tests).
  static const PillBarLook solid = PillBarLook();

  /// Glass only when the user wants it and effects are not reduced (Reduce
  /// effects is on by itself on phones DevicePerformance counts as slow).
  factory PillBarLook.resolve(
    NavAppearance appearance, {
    required bool reduceEffects,
  }) => PillBarLook(
    glass: appearance.glassEnabled && !reduceEffects,
    blurSigma: appearance.blurSigma,
    tintOpacity: appearance.tintOpacity,
    cornerRadius: appearance.cornerRadius,
    showLabels: appearance.showLabels,
  );

  final bool glass;
  final double blurSigma;
  final double tintOpacity;
  final double cornerRadius;
  final bool showLabels;

  @override
  bool operator ==(Object other) =>
      other is PillBarLook &&
      other.glass == glass &&
      other.blurSigma == blurSigma &&
      other.tintOpacity == tintOpacity &&
      other.cornerRadius == cornerRadius &&
      other.showLabels == showLabels;

  @override
  int get hashCode =>
      Object.hash(glass, blurSigma, tintOpacity, cornerRadius, showLabels);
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

/// The v2 offline bar: a dark rounded pill (BitChord style) holding Home,
/// Songs, Library and Client in the user's order, the selected one green
/// on a faint green capsule, with a round Search button beside it.
///
/// Solid, or glass with one grouped backdrop blur for the pill and the
/// button together (a single backdrop read). A tab change only recolors
/// two tabs, and with Reduce effects or system animations off it switches
/// instantly. Right-to-left layouts mirror it on their own (a plain Row).
class PillNavbar extends StatelessWidget {
  const PillNavbar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onSearch,
    this.reduceEffects = false,
    this.order = kDefaultOfflineTabOrder,
    this.look = PillBarLook.solid,
  });

  static const int tabCount = 4;

  /// Index into [order] of the selected tab.
  final int currentIndex;

  /// Called with the index into [order] of the tapped tab.
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  final bool reduceEffects;
  final List<OfflineTab> order;
  final PillBarLook look;

  static PillTab tabFor(AppLocalizations l10n, OfflineTab tab) => switch (tab) {
    OfflineTab.home => PillTab(label: l10n.navHome, svg: AppIcons.home),
    OfflineTab.replay => PillTab(label: l10n.songs, svg: AppIcons.songs),
    OfflineTab.library => PillTab(
      label: l10n.navLibrary,
      svg: AppIcons.library,
    ),
    OfflineTab.client => PillTab(
      label: l10n.navClient,
      icon: LucideIcons.radioTower,
    ),
  };

  static List<PillTab> tabsOf(
    AppLocalizations l10n, [
    List<OfflineTab> order = kDefaultOfflineTabOrder,
  ]) => [for (final t in order) tabFor(l10n, t)];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bool compact = Responsive.isShort(MediaQuery.sizeOf(context));
    final double barHeight = PillNavbarMetrics.barHeight(compact: compact);
    final double systemBottom = MediaQuery.paddingOf(context).bottom;
    final bool instant = reduceEffects || Motion.reducedOf(context);
    final tabs = tabsOf(l10n, order);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        PillNavbarMetrics.horizontalMargin,
        PillNavbarMetrics.topPadding,
        PillNavbarMetrics.horizontalMargin,
        PillNavbarMetrics.bottomMargin(compact: compact) + systemBottom,
      ),
      child: SizedBox(
        height: barHeight,
        child: PillBarGroup(
          look: look,
          child: Row(
            children: [
              Expanded(
                child: PillSurface(
                  circle: false,
                  look: look,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: PillTabStrip(
                      tabs: tabs,
                      currentIndex: currentIndex,
                      keyPrefix: 'pill_nav_tab_',
                      compact: compact,
                      instant: instant,
                      showLabel: look.showLabels,
                      radius: look.cornerRadius,
                      onTap: (i) {
                        AppHaptics.tabSwitch();
                        onTap(i);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: PillNavbarMetrics.gap),
              SizedBox.square(
                dimension: barHeight,
                child: PillSurface(
                  circle: true,
                  look: look,
                  child: Semantics(
                    button: true,
                    label: l10n.search,
                    child: InkWell(
                      key: const ValueKey('pill_nav_search'),
                      customBorder: PillSurface.shapeFor(
                        circle: true,
                        radius: look.cornerRadius,
                      ),
                      onTap: () {
                        AppHaptics.tabSwitch();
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
      ),
    );
  }
}

/// Wraps one whole bar: its own layer (RepaintBoundary), and with glass a
/// BackdropGroup so every glass shape of the bar shares one backdrop read.
class PillBarGroup extends StatelessWidget {
  const PillBarGroup({super.key, required this.look, required this.child});

  final PillBarLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: look.glass ? BackdropGroup(child: child) : child);
}

/// One surface of a v2 bar (the pill or a round button): solid near-black,
/// or the blurred backdrop under a near-black tint.
class PillSurface extends StatelessWidget {
  const PillSurface({
    super.key,
    required this.circle,
    required this.child,
    this.look = PillBarLook.solid,
  });

  final bool circle;
  final Widget child;
  final PillBarLook look;

  static const BorderSide _rim = BorderSide(color: Color(0x17FFFFFF));
  static const BorderSide _glassRim = BorderSide(color: Color(0x26FFFFFF));

  /// The pill is a rounded rectangle of the chosen radius (a stadium once
  /// the radius reaches half its height); a button is a circle while the
  /// radius is at least half its size, else a rounded square that matches
  /// the pill.
  static ShapeBorder shapeFor({
    required bool circle,
    required double radius,
    BorderSide side = BorderSide.none,
  }) {
    if (circle && radius >= 26) return CircleBorder(side: side);
    return RoundedRectangleBorder(
      side: side,
      borderRadius: BorderRadius.all(Radius.circular(radius)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ShapeBorder shape = shapeFor(
      circle: circle,
      radius: look.cornerRadius,
      side: look.glass ? _glassRim : _rim,
    );
    if (!look.glass) {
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
          color: kPillSurface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
    }
    // Glass: the shape clips one grouped backdrop blur (with a little more
    // saturation, so what is under it reads as seen through glass), then
    // the tint and a soft sheen at the top edge. No shadow box under it (it
    // would darken the glass from below).
    final double sigma = look.blurSigma;
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: BackdropFilter.grouped(
        filter: _glassFilter(sigma),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x1FFFFFFF), Color(0x00FFFFFF)],
              stops: [0.0, 0.55],
            ),
          ),
          child: Material(
            color: kPillSurface.withValues(alpha: look.tintOpacity),
            shape: shape,
            child: child,
          ),
        ),
      ),
    );
  }

  static final Map<double, ui.ImageFilter> _filters = {};

  /// Blur plus saturation 1.25, cached per sigma (built once, reused by
  /// every frame and both bars).
  static ui.ImageFilter _glassFilter(double sigma) =>
      _filters[sigma] ??= ui.ImageFilter.compose(
        outer: const ColorFilter.matrix(<double>[
          1.1968, -0.1788, -0.0180, 0, 0, //
          -0.0532, 1.1462, -0.0180, 0, 0, //
          -0.0532, -0.1788, 1.2320, 0, 0, //
          0, 0, 0, 1, 0, //
        ]),
        inner: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      );
}

/// One tab of a v2 bar: icon and (optionally) label, green on a faint green
/// capsule when selected.
class PillTabButton extends StatelessWidget {
  const PillTabButton({
    super.key,
    required this.tab,
    required this.selected,
    required this.compact,
    required this.instant,
    required this.onTap,
    this.showLabel = true,
    this.radius = 31,
    this.drawCapsule = true,
  });

  final PillTab tab;
  final bool selected;
  final bool compact;
  final bool instant;
  final bool showLabel;
  final double radius;
  final VoidCallback onTap;

  /// False inside a [PillTabStrip], which draws one sliding capsule for
  /// all its tabs.
  final bool drawCapsule;

  @override
  Widget build(BuildContext context) {
    final Color color = selected
        ? kNovaGreen
        : Colors.white.withValues(alpha: 0.62);
    final double iconSize = compact ? 19 : (showLabel ? 22 : 24);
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
    // The capsule follows the bar's corners, inset by the pill padding.
    final double capsuleRadius = (radius - 5).clamp(8.0, 40.0);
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
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(capsuleRadius)),
            ),
            color: selected && drawCapsule
                ? kNovaGreen.withValues(alpha: 0.14)
                : Colors.transparent,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              if (showLabel) ...[
                if (!compact) const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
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
            ],
          ),
        ),
      ),
    );
  }
}

/// The tabs of a v2 bar with one selection capsule that springs from tab
/// to tab (and mirrors in right-to-left layouts). The capsule moves with a
/// Transform driven by an AnimationController, so a tab change never lays
/// the bar out again; only the two recolored tabs rebuild. Instant with
/// Reduce effects or system animations off.
class PillTabStrip extends StatefulWidget {
  const PillTabStrip({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
    required this.compact,
    required this.instant,
    this.keyPrefix = 'pill_tab_',
    this.keys,
    this.showLabel = true,
    this.radius = 31,
  });

  final List<PillTab> tabs;

  /// Selected tab; -1 for none (the capsule fades out).
  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool compact;
  final bool instant;

  /// Key of each tab: [keys] when given, else `<keyPrefix><index>`.
  final String keyPrefix;
  final List<Key>? keys;
  final bool showLabel;
  final double radius;

  /// The spring the capsule follows (slightly under-damped: it settles
  /// with a soft overshoot, like the glass bar of v1).
  static const SpringDescription spring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 32,
  );

  @override
  State<PillTabStrip> createState() => _PillTabStripState();
}

class _PillTabStripState extends State<PillTabStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.currentIndex.clamp(0, widget.tabs.length - 1).toDouble(),
  );

  @override
  void didUpdateWidget(covariant PillTabStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    if (widget.currentIndex < 0) return; // keep the capsule where it was
    final double target = widget.currentIndex.toDouble();
    if (widget.instant ||
        Motion.reducedOf(context) ||
        oldWidget.currentIndex < 0) {
      _position.value = target;
    } else {
      _position.animateWith(
        SpringSimulation(
          PillTabStrip.spring,
          _position.value,
          target,
          _position.velocity,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int count = widget.tabs.length;
    final TextDirection dir = Directionality.of(context);
    final double capsuleRadius = (widget.radius - 5).clamp(8.0, 40.0);
    return LayoutBuilder(
      builder: (context, box) {
        final double slot = box.maxWidth / count;
        return Stack(
          children: [
            // The capsule: one layer, moved by a transform.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: slot,
              child: AnimatedOpacity(
                opacity: widget.currentIndex < 0 ? 0 : 1,
                duration: widget.instant
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                child: AnimatedBuilder(
                  animation: _position,
                  builder: (context, child) {
                    final double p = _position.value.clamp(-0.3, count - 0.7);
                    final double x = dir == TextDirection.rtl
                        ? (count - 1 - p) * slot
                        : p * slot;
                    return Transform.translate(
                      offset: Offset(x, 0),
                      child: child,
                    );
                  },
                  child: RepaintBoundary(
                    child: DecoratedBox(
                      key: const ValueKey('pill_capsule'),
                      decoration: ShapeDecoration(
                        color: kNovaGreen.withValues(alpha: 0.15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(capsuleRadius),
                          ),
                          side: BorderSide(
                            color: kNovaGreen.withValues(alpha: 0.22),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (int i = 0; i < count; i++)
                  Expanded(
                    child: PillTabButton(
                      key: widget.keys != null
                          ? widget.keys![i]
                          : ValueKey('${widget.keyPrefix}$i'),
                      tab: widget.tabs[i],
                      selected: i == widget.currentIndex,
                      compact: widget.compact,
                      instant: widget.instant,
                      showLabel: widget.showLabel,
                      radius: widget.radius,
                      drawCapsule: false,
                      onTap: () => widget.onTap(i),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
