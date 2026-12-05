import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/glass/glass_cluster.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/core/motion/nova_motion.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

import 'bar_dock_geometry.dart';
import 'client_navbar.dart';
import 'pill_navbar.dart';

export 'bar_dock_geometry.dart';

/// Start of the selection lens for a (fractional) [position], in RTL
/// counted from the right. Pure, for tests.
double liquidLensOffset({
  required double position,
  required int count,
  required double slotWidth,
  required TextDirection direction,
}) {
  final double p = direction == TextDirection.rtl
      ? (count - 1) - position
      : position;
  return p * slotWidth;
}

/// Height of the bar for a collapse amount (0 = full, 1 = shrunk).
double liquidBarHeight({required bool compact, required double collapse}) {
  final double full = PillNavbarMetrics.barHeight(compact: compact);
  final double small = compact ? 44 : GlassTokens.tabBarCollapsedHeight;
  return full + (small - full) * collapse.clamp(0.0, 1.0);
}

/// The iOS 26 style floating Liquid Glass tab bar, for both the offline
/// tabs and the Client tabs: a glass capsule of tabs whose selection is a
/// lighter glass lens that springs (and stretches a little) between them, a
/// round glass Search button at the end and, in the Client, a round glass
/// back button at the start.
///
/// It shrinks while the page scrolls down ([collapsed]) and grows back on
/// the way up or at the top: labels fade, the bar gets lower. Same slot
/// sizes as the pill bar, so the mini player and the pages keep their
/// places.
///
/// Cheap: the glass surfaces share one backdrop read (BackdropGroup), the
/// lens moves by a Transform driven by an AnimationController, and nothing
/// rebuilds the shell.
class LiquidTabBar extends StatefulWidget {
  const LiquidTabBar({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
    this.onSearch,
    this.searchSelected = false,
    this.onBack,
    this.backLabel,
    this.collapsed,
    this.collapseAnimation,
    this.keyPrefix = 'liquid_tab_',
    this.keyNames,
    this.searchKey = const ValueKey('liquid_nav_search'),
    this.dockMini = false,
    this.backdropKey,
  });

  /// The offline bar in the user's tab order.
  factory LiquidTabBar.offline({
    Key? key,
    required AppLocalizations l10n,
    required List<OfflineTab> order,
    required int currentIndex,
    required ValueChanged<int> onTap,
    required VoidCallback onSearch,
    ValueNotifier<bool>? collapsed,
    Animation<double>? collapseAnimation,
    bool dockMini = false,
    BackdropKey? backdropKey,
  }) => LiquidTabBar(
    key: key,
    tabs: [for (final t in order) PillNavbar.tabFor(l10n, t)],
    currentIndex: currentIndex,
    onTap: onTap,
    onSearch: onSearch,
    collapsed: collapsed,
    collapseAnimation: collapseAnimation,
    dockMini: dockMini,
    backdropKey: backdropKey,
  );

  /// The Client bar: back to the offline bar, then Home, Explore, Radio,
  /// Library, with Search as the round button.
  factory LiquidTabBar.client({
    Key? key,
    required AppLocalizations l10n,
    required ClientTab current,
    required ValueChanged<ClientTab> onTap,
    required VoidCallback onBack,
    ValueNotifier<bool>? collapsed,
  }) {
    const tabs = [
      ClientTab.home,
      ClientTab.explore,
      ClientTab.radio,
      ClientTab.library,
    ];
    return LiquidTabBar(
      key: key,
      tabs: [for (final t in tabs) ClientNavbar.tabFor(l10n, t)],
      currentIndex: tabs.indexOf(current),
      onTap: (i) => onTap(tabs[i]),
      onSearch: () => onTap(ClientTab.search),
      searchSelected: current == ClientTab.search,
      onBack: onBack,
      backLabel: l10n.clientNavBackToOffline,
      collapsed: collapsed,
      keyPrefix: 'client_nav_tab_',
      keyNames: [for (final t in tabs) t.name],
      searchKey: const ValueKey('client_nav_tab_search'),
    );
  }

  final List<PillTab> tabs;

  /// Selected tab, or -1 when none is (Search is).
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onSearch;
  final bool searchSelected;

  /// When set, a round back button sits at the start.
  final VoidCallback? onBack;
  final String? backLabel;

  /// Whether the page under it is scrolled down (shrinks the bar).
  final ValueListenable<bool>? collapsed;

  /// 1.1.1: the fold amount (0 = full, 1 = folded) from the shell, which
  /// drives the mini player's docking with the same controller. When null
  /// the bar runs its own, on the same timing ([NovaMotion.barFold]).
  final Animation<double>? collapseAnimation;

  /// Tab keys are `$keyPrefix$index`, or for the Client the tab's name.
  final String keyPrefix;

  /// Names used in the tab keys instead of the index.
  final List<String>? keyNames;
  final Key searchKey;

  /// 1.5: whether the mini player docks into the folded bar. When true,
  /// scrolling down folds the bar into three pieces on one row: a round
  /// button with the current tab, a gap in the middle that the mini player
  /// itself glides into (1.1.2: the shell's music bar morphs, nothing is
  /// swapped), and the round Search button.
  final bool dockMini;

  /// Shared with the mini player so the whole bottom cluster reads the
  /// backdrop once (1.1.2).
  final BackdropKey? backdropKey;

  @override
  State<LiquidTabBar> createState() => _LiquidTabBarState();
}

class _LiquidTabBarState extends State<LiquidTabBar>
    with TickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.currentIndex.clamp(0, widget.tabs.length - 1).toDouble(),
  );
  late final AnimationController _collapse = AnimationController(
    vsync: this,
    duration: NovaMotion.barFold,
    value: (widget.collapsed?.value ?? false) ? 1 : 0,
  );

  Animation<double> get _fold => widget.collapseAnimation ?? _collapse;

  @override
  void initState() {
    super.initState();
    widget.collapsed?.addListener(_onCollapsed);
  }

  @override
  void didUpdateWidget(covariant LiquidTabBar old) {
    super.didUpdateWidget(old);
    if (old.collapsed != widget.collapsed) {
      old.collapsed?.removeListener(_onCollapsed);
      widget.collapsed?.addListener(_onCollapsed);
      _onCollapsed();
    }
    if (old.currentIndex != widget.currentIndex && widget.currentIndex >= 0) {
      final double target = widget.currentIndex.toDouble();
      if (MediaQuery.disableAnimationsOf(context) || old.currentIndex < 0) {
        _position.value = target;
      } else {
        _position.animateWith(
          SpringSimulation(
            GlassTokens.springBouncy,
            _position.value,
            target,
            _position.velocity,
          ),
        );
      }
    }
  }

  void _onCollapsed() {
    final bool c = widget.collapsed?.value ?? false;
    // The shell's controller runs the fold itself.
    if (widget.collapseAnimation != null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _collapse.value = c ? 1 : 0;
    } else {
      // No overshoot either way (the bouncy curve pushed the bar past its
      // full size on the way back).
      _collapse.animateTo(
        c ? 1 : 0,
        duration: NovaMotion.scaled(NovaMotion.barFold),
        curve: NovaMotion.fold,
      );
    }
  }

  void _expand() {
    final c = widget.collapsed;
    if (c is ValueNotifier<bool>) c.value = false;
  }

  @override
  void dispose() {
    widget.collapsed?.removeListener(_onCollapsed);
    _position.dispose();
    _collapse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool compact = Responsive.isShort(MediaQuery.sizeOf(context));
    final double systemBottom = MediaQuery.paddingOf(context).bottom;
    final colors = GlassColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final double full = PillNavbarMetrics.barHeight(compact: compact);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        PillNavbarMetrics.horizontalMargin,
        PillNavbarMetrics.topPadding,
        PillNavbarMetrics.horizontalMargin,
        PillNavbarMetrics.bottomMargin(compact: compact) + systemBottom,
      ),
      child: SizedBox(
        height: full,
        // Laid out once; the fold only moves paint (1.1.2).
        child: LayoutBuilder(
          builder: (context, box) =>
              _fold3(context, box.maxWidth, full, compact, colors, l10n),
        ),
      ),
    );
  }
}

/// Where the pieces of the Liquid Glass bar are at fold amount [c] (0 =
/// open, 1 = folded), in the bar's local box ([width] x [full]). Pure, for
/// tests. In the docked fold the tabs capsule becomes a circle at the
/// start; otherwise it only gets lower. The round buttons shrink in place,
/// bottom-aligned. Mirrored in RTL.
class LiquidFoldGeometry {
  LiquidFoldGeometry({
    required this.width,
    required this.full,
    required this.small,
    required this.back,
    required this.search,
    required this.docked,
    required this.rtl,
  });

  final double width;
  final double full;

  /// Height of the folded pieces.
  final double small;
  final bool back;
  final bool search;
  final bool docked;
  final bool rtl;

  static const double gap = PillNavbarMetrics.gap;

  double get backW => back ? full + gap : 0;
  double get searchW => search ? full + gap : 0;
  double get tabsFull => (width - backW - searchW).clamp(full, width);

  Rect _dir(double start, double top, double w, double h) =>
      Rect.fromLTWH(rtl ? width - start - w : start, top, w, h);

  double _l(double a, double b, double c) => a + (b - a) * c;

  Rect tabs(double c) {
    final double h = _l(full, small, c);
    final double w = docked ? _l(tabsFull, small, c) : tabsFull;
    return _dir(backW, full - h, w, h);
  }

  Rect searchButton(double c) {
    final double h = _l(full, small, c);
    return _dir(width - h, full - h, h, h);
  }

  Rect backButton(double c) {
    final double h = _l(full, small, c);
    return _dir(0, full - h, h, h);
  }

  List<RRect> shapes(double c) => [
    _pill(tabs(c)),
    if (search) _pill(searchButton(c)),
    if (back) _pill(backButton(c)),
  ];

  static RRect _pill(Rect r) =>
      RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide / 2));
}

extension on _LiquidTabBarState {
  /// The bar at any fold amount. Every piece is laid out once at its open
  /// size; the fold (one controller) only moves the glass (one clip, one
  /// backdrop read: GlassCluster), fades the tab row out and the current
  /// tab's icon in, and translates the round buttons' icons. No child is
  /// added or removed during the fold, nothing is laid out per frame.
  Widget _fold3(
    BuildContext context,
    double width,
    double full,
    bool compact,
    GlassColors colors,
    AppLocalizations l10n,
  ) {
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final bool docked = widget.dockMini;
    final g = LiquidFoldGeometry(
      width: width,
      full: full,
      small: docked
          ? liquidDockedHeight(compact: compact)
          : (compact ? 44 : GlassTokens.tabBarCollapsedHeight),
      back: widget.onBack != null,
      search: widget.onSearch != null,
      docked: docked,
      rtl: rtl,
    );
    final Animation<double> fold = _fold;
    double c() => fold.value.clamp(0.0, 1.0);
    final int cur = widget.currentIndex.clamp(0, widget.tabs.length - 1);
    final PillTab tab = widget.tabs[cur];
    final Color iconColor = widget.currentIndex >= 0
        ? GlassTokens.accentInkOf(context)
        : colors.onGlass;
    // Fades read straight off the controller (no rebuild).
    final Animation<double> rowFade = fold.drive(
      Animatable<double>.fromCallback(
        (v) => docked ? (1 - v * 2).clamp(0.0, 1.0) : 1.0,
      ),
    );
    final Animation<double> labelFade = fold.drive(
      Animatable<double>.fromCallback((v) => (1 - v * 1.6).clamp(0.0, 1.0)),
    );
    final Animation<double> iconFade = fold.drive(
      Animatable<double>.fromCallback((v) => (v * 2 - 1).clamp(0.0, 1.0)),
    );
    final Rect tabsOpen = g.tabs(0);
    final Rect circle = g.tabs(1);

    Widget roundIcon(Rect Function(double) rectAt, Widget icon) =>
        AnimatedBuilder(
          animation: fold,
          child: icon,
          builder: (context, child) {
            final Offset d = rectAt(c()).center - rectAt(0).center;
            return Transform.translate(offset: d, child: child);
          },
        );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GlassCluster(
            key: const ValueKey('liquid_bar_glass'),
            shapes: () => g.shapes(c()),
            repaint: fold,
            backdropKey: widget.backdropKey,
          ),
        ),
        // The tab row at its open size; it lowers with the capsule and
        // fades out in the docked fold. Taps only while open.
        Positioned.fromRect(
          key: const ValueKey('liquid_tabs_piece'),
          rect: tabsOpen,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: fold,
              child: _Tabs(
                tabs: widget.tabs,
                currentIndex: widget.currentIndex,
                position: _position,
                labelOpacity: labelFade,
                compact: compact,
                colors: colors,
                keyPrefix: widget.keyPrefix,
                keyNames: widget.keyNames,
                onTap: (i) {
                  AppHaptics.tabSwitch();
                  widget.onTap(i);
                },
              ),
              builder: (context, child) {
                final Rect now = g.tabs(c());
                return IgnorePointer(
                  ignoring: c() > 0.5,
                  child: FadeTransition(
                    opacity: rowFade,
                    child: ClipRRect(
                      clipper: _MovingPill(now.shift(-tabsOpen.topLeft)),
                      child: Transform.translate(
                        offset: Offset(0, (now.center.dy - tabsOpen.center.dy)),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (docked)
          // The current tab as a round button; a tap opens the bar back.
          Positioned.fromRect(
            rect: circle,
            child: AnimatedBuilder(
              animation: fold,
              builder: (context, child) =>
                  IgnorePointer(ignoring: c() <= 0.5, child: child),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _expand,
                child: FadeTransition(
                  key: const ValueKey('liquid_current_tab'),
                  opacity: iconFade,
                  child: Semantics(
                    button: true,
                    label: tab.label,
                    child: Center(
                      child: tab.svg != null
                          ? SvgPicture.asset(
                              tab.svg!,
                              width: 23,
                              height: 23,
                              colorFilter: ColorFilter.mode(
                                iconColor,
                                BlendMode.srcIn,
                              ),
                            )
                          : Icon(tab.icon, size: 23, color: iconColor),
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          // Folded (no mini player): a tap on the low capsule opens it.
          Positioned.fromRect(
            rect: circle,
            child: AnimatedBuilder(
              animation: fold,
              builder: (context, child) =>
                  IgnorePointer(ignoring: c() <= 0.5, child: child),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _expand,
              ),
            ),
          ),
        if (widget.onBack != null)
          Positioned.fromRect(
            rect: g.backButton(0),
            child: _RoundButton(
              key: const ValueKey('client_nav_back'),
              tooltip: widget.backLabel,
              onTap: () {
                AppHaptics.tabSwitch();
                widget.onBack!();
              },
              child: roundIcon(
                g.backButton,
                Icon(
                  Icons.arrow_back_rounded,
                  size: compact ? 19 : 21,
                  color: colors.onGlass,
                ),
              ),
            ),
          ),
        if (widget.onSearch != null)
          Positioned.fromRect(
            rect: g.searchButton(0),
            child: _RoundButton(
              key: widget.searchKey,
              tooltip: l10n.search,
              selected: widget.searchSelected,
              onTap: () {
                AppHaptics.tabSwitch();
                widget.onSearch!();
              },
              child: roundIcon(
                g.searchButton,
                Icon(
                  LucideIcons.search,
                  size: compact ? 20 : 22,
                  color: widget.searchSelected
                      ? GlassTokens.accentInkOf(context)
                      : colors.onGlass,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Clips the tab row to the capsule's current shape (paint-time only).
class _MovingPill extends CustomClipper<RRect> {
  _MovingPill(this.rect);

  final Rect rect;

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2));

  @override
  bool shouldReclip(_MovingPill old) => old.rect != rect;
}

/// A round button over the bar's glass (the glass itself is drawn by the
/// bar's GlassCluster): press response, tooltip, selection tint.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.onTap,
    required this.child,
    this.tooltip,
    this.selected = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final String? tooltip;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    Widget b = GlassPressable(
      onTap: onTap,
      semanticLabel: tooltip,
      child: selected
          ? DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: GlassTokens.accent.withValues(alpha: 0.22),
              ),
              child: Center(child: child),
            )
          : Center(child: child),
    );
    if (tooltip != null) b = Tooltip(message: tooltip, child: b);
    return b;
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.tabs,
    required this.currentIndex,
    required this.position,
    required this.labelOpacity,
    required this.compact,
    required this.colors,
    required this.keyPrefix,
    required this.keyNames,
    required this.onTap,
  });

  final List<String>? keyNames;
  final List<PillTab> tabs;
  final int currentIndex;
  final AnimationController position;
  final Animation<double> labelOpacity;
  final bool compact;
  final GlassColors colors;
  final String keyPrefix;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final TextDirection dir = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        const double inset = 4;
        final double slot = (box.maxWidth - inset * 2) / tabs.length;
        return Stack(
          children: [
            if (currentIndex >= 0)
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: position,
                    builder: (context, _) {
                      final double x = liquidLensOffset(
                        position: position.value,
                        count: tabs.length,
                        slotWidth: slot,
                        direction: dir,
                      );
                      // The lens stretches along its travel and thins a
                      // little across it, by its speed (tabs per second).
                      final double sv = position.velocity.abs() / 10;
                      final double stretchX =
                          1 / (1 - (sv * 0.75).clamp(0.0, 0.2));
                      final double squashY = 1 - (sv * 0.25).clamp(0.0, 0.2);
                      return Padding(
                        padding: const EdgeInsets.all(inset),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Transform.translate(
                            offset: Offset(x, 0),
                            child: Transform.scale(
                              scaleX: stretchX,
                              scaleY: squashY,
                              child: SizedBox(
                                width: slot,
                                height: double.infinity,
                                child: const _SelectionLens(),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(inset),
              child: Row(
                children: [
                  for (int i = 0; i < tabs.length; i++)
                    Expanded(
                      child: _TabButton(
                        key: ValueKey('$keyPrefix${keyNames?[i] ?? i}'),
                        tab: tabs[i],
                        selected: i == currentIndex,
                        labelOpacity: labelOpacity,
                        compact: compact,
                        colors: colors,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The lighter glass drop under the selected tab.
class _SelectionLens extends StatelessWidget {
  const _SelectionLens();

  @override
  Widget build(BuildContext context) {
    final bool light = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(GlassTokens.radiusCapsule),
          side: BorderSide(
            color: Colors.white.withValues(alpha: light ? 0.7 : 0.16),
            width: 0.8,
          ),
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: light
              ? [
                  Colors.white.withValues(alpha: 0.85),
                  Colors.white.withValues(alpha: 0.6),
                ]
              : [
                  Colors.white.withValues(alpha: 0.17),
                  Colors.white.withValues(alpha: 0.08),
                ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    super.key,
    required this.tab,
    required this.selected,
    required this.labelOpacity,
    required this.compact,
    required this.colors,
    required this.onTap,
  });

  final PillTab tab;
  final bool selected;
  final Animation<double> labelOpacity;
  final bool compact;
  final GlassColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = selected
        ? GlassTokens.accentInkOf(context)
        : colors.onGlass;
    // Labels are always laid out (no relayout or size jump mid-fold);
    // the fold fades them and lets the icon settle to the middle.
    final bool showLabel = !compact;
    const double iconSize = 22;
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!showLabel)
              icon
            else
              AnimatedBuilder(
                animation: labelOpacity,
                child: icon,
                // Half the label block (2 + 12 px): centred once it's gone.
                builder: (context, child) => Transform.translate(
                  offset: Offset(0, 7 * (1 - labelOpacity.value)),
                  child: child,
                ),
              ),
            if (showLabel) ...[
              const SizedBox(height: 2),
              FadeTransition(
                opacity: labelOpacity,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    height: 1.15,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
