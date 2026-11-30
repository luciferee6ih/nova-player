import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

import 'pill_navbar.dart';

/// The second bar, shown while the user is in the Client section (BitChord
/// style): Home, Explore, Radio, Library and Search in one pill, and at the
/// start a round button back to the offline bar.
///
/// Same sizes and look as [PillNavbar] (solid or glass), so the swap
/// between the two bars never moves the mini player. Mirrors in
/// right-to-left layouts (a plain Row): the back button sits on the right
/// in Persian, its arrow pointing right.
class ClientNavbar extends StatelessWidget {
  const ClientNavbar({
    super.key,
    required this.current,
    required this.onTap,
    required this.onBack,
    this.reduceEffects = false,
    this.look = PillBarLook.solid,
  });

  final ClientTab current;
  final ValueChanged<ClientTab> onTap;

  /// Back to the offline bar.
  final VoidCallback onBack;
  final bool reduceEffects;
  final PillBarLook look;

  static PillTab tabFor(AppLocalizations l10n, ClientTab tab) => switch (tab) {
    ClientTab.home => PillTab(label: l10n.navHome, icon: LucideIcons.house),
    ClientTab.explore => PillTab(
      label: l10n.clientNavExplore,
      icon: LucideIcons.compass,
    ),
    ClientTab.radio => PillTab(
      label: l10n.clientNavRadio,
      icon: LucideIcons.radio,
    ),
    ClientTab.library => PillTab(
      label: l10n.navLibrary,
      icon: LucideIcons.libraryBig,
    ),
    ClientTab.search => PillTab(label: l10n.search, icon: LucideIcons.search),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bool compact = Responsive.isShort(MediaQuery.sizeOf(context));
    final double barHeight = PillNavbarMetrics.barHeight(compact: compact);
    final double systemBottom = MediaQuery.paddingOf(context).bottom;
    final bool instant = reduceEffects || Motion.reducedOf(context);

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
              SizedBox.square(
                dimension: barHeight,
                child: PillSurface(
                  circle: true,
                  look: look,
                  child: Semantics(
                    button: true,
                    label: l10n.clientNavBackToOffline,
                    excludeSemantics: true,
                    child: Tooltip(
                      message: l10n.clientNavBackToOffline,
                      child: InkWell(
                        key: const ValueKey('client_nav_back'),
                        customBorder: PillSurface.shapeFor(
                          circle: true,
                          radius: look.cornerRadius,
                        ),
                        onTap: () {
                          AppHaptics.tick();
                          onBack();
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Material's back arrow follows the text
                            // direction (points right in Persian).
                            Icon(
                              Icons.arrow_back_rounded,
                              size: compact ? 19 : 21,
                              color: Colors.white,
                            ),
                            if (look.showLabels && !compact) ...[
                              const SizedBox(height: 2),
                              Text(
                                l10n.clientNavOffline,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: AppFonts.jostStyle(
                                  textStyle: const TextStyle(inherit: false),
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: PillNavbarMetrics.gap),
              Expanded(
                child: PillSurface(
                  circle: false,
                  look: look,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: PillTabStrip(
                      tabs: [for (final t in ClientTab.values) tabFor(l10n, t)],
                      keys: [
                        for (final t in ClientTab.values)
                          ValueKey('client_nav_tab_${t.name}'),
                      ],
                      currentIndex: ClientTab.values.indexOf(current),
                      compact: compact,
                      instant: instant,
                      showLabel: look.showLabels,
                      radius: look.cornerRadius,
                      onTap: (i) {
                        AppHaptics.tick();
                        onTap(ClientTab.values[i]);
                      },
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

/// Swaps the offline bar and the Client bar. Both stay built with their
/// current selection, so the bar being left keeps animating (the offline
/// bar's capsule springs onto Client as it goes) while the arriving bar
/// glides in from the side and fades up (340 ms, mirrored in right-to-left
/// layouts). The hidden bar is offstage (not painted, tickers off).
/// Instant with Reduce effects or system animations off. Each bar keeps
/// its own layer.
class BottomBarSwitcher extends StatefulWidget {
  const BottomBarSwitcher({
    super.key,
    required this.clientMode,
    required this.offlineBar,
    required this.clientBar,
    this.instant = false,
  });

  final bool clientMode;
  final Widget offlineBar;
  final Widget clientBar;
  final bool instant;

  static const Duration duration = Duration(milliseconds: 340);

  @override
  State<BottomBarSwitcher> createState() => _BottomBarSwitcherState();
}

class _BottomBarSwitcherState extends State<BottomBarSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: BottomBarSwitcher.duration,
    value: widget.clientMode ? 1 : 0,
  )..addStatusListener(_onStatus);

  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _t,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  void _onStatus(AnimationStatus status) {
    // Only the ends change what is offstage.
    if (status.isCompleted || status.isDismissed) setState(() {});
  }

  @override
  void didUpdateWidget(covariant BottomBarSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clientMode == widget.clientMode) return;
    final double target = widget.clientMode ? 1 : 0;
    if (widget.instant || Motion.reducedOf(context)) {
      _t.value = target;
    } else {
      _t.animateTo(target);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _t.dispose();
    super.dispose();
  }

  Widget _layer({
    required Key key,
    required Widget bar,
    required Animation<double> shown,
    required bool active,
    required bool hidden,
    required double fromX,
  }) {
    return IgnorePointer(
      key: key,
      ignoring: !active,
      child: Offstage(
        offstage: hidden,
        child: TickerMode(
          enabled: !hidden,
          child: FadeTransition(
            opacity: shown,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: Offset(fromX, 0),
                end: Offset.zero,
              ).animate(shown),
              child: bar,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final double dir = rtl ? -1 : 1;
    final bool client = widget.clientMode;
    final bool moving = _t.isAnimating;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        _layer(
          key: const ValueKey('offline_bar'),
          bar: widget.offlineBar,
          shown: ReverseAnimation(_curve),
          active: !client,
          hidden: client && !moving && _t.value == 1,
          fromX: -0.22 * dir,
        ),
        _layer(
          key: const ValueKey('client_bar'),
          bar: widget.clientBar,
          shown: _curve,
          active: client,
          hidden: !client && !moving && _t.value == 0,
          fromX: 0.22 * dir,
        ),
      ],
    );
  }
}
