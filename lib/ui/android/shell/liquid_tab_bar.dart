import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/core/motion/nova_motion.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

import 'client_navbar.dart';
import 'pill_navbar.dart';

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
    this.dockedCenter,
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
    Widget? dockedCenter,
  }) => LiquidTabBar(
    key: key,
    tabs: [for (final t in order) PillNavbar.tabFor(l10n, t)],
    currentIndex: currentIndex,
    onTap: onTap,
    onSearch: onSearch,
    collapsed: collapsed,
    collapseAnimation: collapseAnimation,
    dockedCenter: dockedCenter,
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

  /// 1.5: the mini player. When set, scrolling down folds the bar into
  /// three pieces on one row: a round button with the current tab, this
  /// widget as a wide capsule in the middle, and the round Search button.
  /// Scrolling up opens it back into the full bar.
  final Widget? dockedCenter;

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
        child: AnimatedBuilder(
          animation: _fold,
          builder: (context, _) {
            final double c = _fold.value.clamp(0.0, 1.0);
            if (widget.dockedCenter != null) {
              return _docked(context, c, compact, colors, l10n);
            }
            final double h = liquidBarHeight(compact: compact, collapse: c);
            final double labelOpacity = (1 - c * 1.6).clamp(0.0, 1.0);
            return Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: h,
                child: BackdropGroup(
                  child: Row(
                    children: [
                      if (widget.onBack != null) ...[
                        _RoundGlass(
                          key: const ValueKey('client_nav_back'),
                          size: h,
                          tooltip: widget.backLabel,
                          onTap: () {
                            AppHaptics.tabSwitch();
                            widget.onBack!();
                          },
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: compact ? 19 : 21,
                            color: colors.onGlass,
                          ),
                        ),
                        const SizedBox(width: PillNavbarMetrics.gap),
                      ],
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.deferToChild,
                          onTap: c > 0.5 ? _expand : null,
                          child: LiquidGlass.capsule(
                            child: _Tabs(
                              tabs: widget.tabs,
                              currentIndex: widget.currentIndex,
                              position: _position,
                              labelOpacity: labelOpacity,
                              compact: compact || c > 0.5,
                              colors: colors,
                              keyPrefix: widget.keyPrefix,
                              keyNames: widget.keyNames,
                              onTap: (i) {
                                AppHaptics.tabSwitch();
                                widget.onTap(i);
                              },
                            ),
                          ),
                        ),
                      ),
                      if (widget.onSearch != null) ...[
                        const SizedBox(width: PillNavbarMetrics.gap),
                        _RoundGlass(
                          key: widget.searchKey,
                          size: h,
                          tooltip: l10n.search,
                          selected: widget.searchSelected,
                          onTap: () {
                            AppHaptics.tabSwitch();
                            widget.onSearch!();
                          },
                          child: Icon(
                            LucideIcons.search,
                            size: compact ? 20 : 22,
                            color: widget.searchSelected
                                ? GlassTokens.accentInkOf(context)
                                : colors.onGlass,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Height of the folded bar with the mini player docked in it.
double liquidDockedHeight({required bool compact}) => compact ? 46 : 54;

extension on _LiquidTabBarState {
  /// The three-piece fold (see [LiquidTabBar.dockedCenter]) at collapse
  /// amount [c]: the tabs capsule narrows to a circle at the start showing
  /// the current tab, the mini player slides down into the middle, Search
  /// stays at the end. The tabs keep their full-width layout inside the
  /// narrowing capsule (no relayout of the tabs per frame).
  Widget _docked(
    BuildContext context,
    double c,
    bool compact,
    GlassColors colors,
    AppLocalizations l10n,
  ) {
    final double full = PillNavbarMetrics.barHeight(compact: compact);
    final double h = full + (liquidDockedHeight(compact: compact) - full) * c;
    const double g = PillNavbarMetrics.gap;
    final bool back = widget.onBack != null;
    final bool search = widget.onSearch != null;
    return Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        height: h,
        child: LayoutBuilder(
          builder: (context, box) {
            final double w = box.maxWidth;
            final double backW = back ? h + g : 0;
            final double searchW = search ? h + g : 0;
            final double tabsFull = (w - backW - searchW).clamp(h, w);
            final double tabsW = tabsFull + (h - tabsFull) * c;
            // The middle piece opens out of the shrinking tabs capsule: its
            // start follows the capsule's end edge, so the two never
            // overlap mid-fold and the capsule reads as splitting in two.
            final double pillStart = backW + tabsW + g;
            final double pillW = (w - pillStart - searchW).clamp(0.0, w);
            final int cur = widget.currentIndex.clamp(
              0,
              widget.tabs.length - 1,
            );
            final PillTab tab = widget.tabs[cur];
            final Color iconColor = widget.currentIndex >= 0
                ? GlassTokens.accentInkOf(context)
                : colors.onGlass;
            final double fullOpacity = (1 - c * 2).clamp(0.0, 1.0);
            final double iconOpacity = (c * 2 - 1).clamp(0.0, 1.0);
            final double pillT = Curves.easeOut.transform(
              ((c - 0.45) / 0.45).clamp(0.0, 1.0),
            );
            return BackdropGroup(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (back)
                    PositionedDirectional(
                      start: 0,
                      top: 0,
                      bottom: 0,
                      width: h,
                      child: _RoundGlass(
                        key: const ValueKey('client_nav_back'),
                        size: h,
                        tooltip: widget.backLabel,
                        onTap: () {
                          AppHaptics.tabSwitch();
                          widget.onBack!();
                        },
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: compact ? 19 : 21,
                          color: colors.onGlass,
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    key: const ValueKey('liquid_tabs_piece'),
                    start: backW,
                    top: 0,
                    bottom: 0,
                    width: tabsW,
                    child: GestureDetector(
                      behavior: HitTestBehavior.deferToChild,
                      onTap: c > 0.5 ? _expand : null,
                      child: LiquidGlass.capsule(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (fullOpacity > 0)
                              IgnorePointer(
                                ignoring: c > 0.5,
                                child: Opacity(
                                  opacity: fullOpacity,
                                  child: OverflowBox(
                                    alignment: AlignmentDirectional.centerStart,
                                    minWidth: tabsFull,
                                    maxWidth: tabsFull,
                                    child: _Tabs(
                                      tabs: widget.tabs,
                                      currentIndex: widget.currentIndex,
                                      position: _position,
                                      labelOpacity: (1 - c * 1.6).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      compact: compact || c > 0.3,
                                      colors: colors,
                                      keyPrefix: widget.keyPrefix,
                                      keyNames: widget.keyNames,
                                      onTap: (i) {
                                        AppHaptics.tabSwitch();
                                        widget.onTap(i);
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            if (iconOpacity > 0)
                              Opacity(
                                key: const ValueKey('liquid_current_tab'),
                                opacity: iconOpacity,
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
                                        : Icon(
                                            tab.icon,
                                            size: 23,
                                            color: iconColor,
                                          ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (pillT > 0 && pillW > h)
                    PositionedDirectional(
                      key: const ValueKey('liquid_docked_piece'),
                      start: pillStart,
                      top: 0,
                      bottom: 0,
                      width: pillW,
                      child: IgnorePointer(
                        ignoring: c < 0.6,
                        // Takes over from the mini player, which shrinks
                        // onto this place with the same controller (see
                        // the shell's _DockedAway): fades and settles in
                        // over the second half, no slide of its own.
                        child: Opacity(
                          opacity: pillT,
                          child: Transform.scale(
                            scale: 0.94 + 0.06 * pillT,
                            child: widget.dockedCenter,
                          ),
                        ),
                      ),
                    ),
                  if (search)
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      bottom: 0,
                      width: h,
                      child: _RoundGlass(
                        key: widget.searchKey,
                        size: h,
                        tooltip: l10n.search,
                        selected: widget.searchSelected,
                        onTap: () {
                          AppHaptics.tabSwitch();
                          widget.onSearch!();
                        },
                        child: Icon(
                          LucideIcons.search,
                          size: compact ? 20 : 22,
                          color: widget.searchSelected
                              ? GlassTokens.accentInkOf(context)
                              : colors.onGlass,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RoundGlass extends StatelessWidget {
  const _RoundGlass({
    super.key,
    required this.size,
    required this.onTap,
    required this.child,
    this.tooltip,
    this.selected = false,
  });

  final double size;
  final VoidCallback onTap;
  final Widget child;
  final String? tooltip;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    Widget b = GlassPressable(
      onTap: onTap,
      semanticLabel: tooltip,
      borderRadius: BorderRadius.circular(size / 2),
      child: SizedBox.square(
        dimension: size,
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(size / 2),
          tint: selected
              ? Color.lerp(const Color(0xFF1C1C1E), GlassTokens.accent, 0.25)
              : null,
          child: Center(child: child),
        ),
      ),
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
  final double labelOpacity;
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
  final double labelOpacity;
  final bool compact;
  final GlassColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = selected
        ? GlassTokens.accentInkOf(context)
        : colors.onGlass;
    final bool showLabel = labelOpacity > 0.01 && !compact;
    final double iconSize = showLabel ? 22 : 23;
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
            icon,
            if (showLabel) ...[
              const SizedBox(height: 2),
              Opacity(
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
