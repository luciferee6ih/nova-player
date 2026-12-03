import 'package:nova_player/core/theme/cover_tint.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/core/theme/app_icons.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';
import '../widgets/premium_section.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';

class PremiumNavbar extends ConsumerWidget {
  /// Index into [order] of the selected tab.
  final int currentIndex;

  /// Called with the index into [order] of the tapped tab.
  final Function(int) onTap;

  /// The tabs in the user's order (Home, Songs, Library and Client).
  final List<OfflineTab> order;

  static final Map<OfflineTab, GlobalKey> _keys = {
    for (final t in OfflineTab.values)
      t: GlobalKey(debugLabel: 'nav_${t.name}'),
  };

  const PremiumNavbar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.order = kDefaultOfflineTabOrder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final accentColor = CoverTint.accentOf(context, settings.accent);
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final useBlur = settings.enableDynamicTheming || settings.frostedNavbar;
    final l10n = AppLocalizations.of(context)!;

    // Landscape phones are short - the portrait-tuned 72dp bar plus its
    // padding (90dp total, see navbarHeight in android_main_screen.dart) ate
    // a disproportionate slice of the little vertical room available there.
    // Shrink the bar itself and its icon/label on a short window; untouched
    // in portrait.
    final bool isCompact = Responsive.isShort(MediaQuery.sizeOf(context));
    final double navHeight = isCompact ? 56.0 : 72.0;
    final double navIconSize =
        (isCompact ? AppIcons.navbarIcon * 0.78 : AppIcons.navbarIcon).s;
    final double navFontSize = (isCompact ? 14.0 : 17.0).ts;
    final int selected = currentIndex.clamp(0, order.length - 1);

    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        2,
        16,
        (isCompact ? 8 : 16) + bottomPadding,
      ),
      child: SizedBox(
        height: navHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double gapSize = 6.s;

            // [showLabel] is false for the tabs of a section shared by
            // three: there is no room for three labels side by side.
            _NavItem item(int index, {bool showLabel = true}) {
              final tab = order[index];
              return _NavItem(
                key: _keys[tab],
                iconPath: switch (tab) {
                  OfflineTab.home => AppIcons.home,
                  OfflineTab.replay => AppIcons.songs,
                  OfflineTab.library => AppIcons.library,
                  OfflineTab.client => null,
                },
                icon: tab == OfflineTab.client ? LucideIcons.radioTower : null,
                label: switch (tab) {
                  OfflineTab.home => l10n.home,
                  OfflineTab.replay => l10n.songs,
                  OfflineTab.library => l10n.library,
                  OfflineTab.client => l10n.navClient,
                },
                showLabel: showLabel,
                isSelected: index == selected,
                accentColor: accentColor,
                iconSize: navIconSize,
                fontSize: navFontSize,
              );
            }

            const leftEnd = BorderRadius.only(
              topLeft: Radius.circular(36),
              bottomLeft: Radius.circular(36),
              topRight: Radius.circular(12),
              bottomRight: Radius.circular(12),
            );
            const rightEnd = BorderRadius.only(
              topLeft: Radius.circular(12),
              bottomLeft: Radius.circular(12),
              topRight: Radius.circular(36),
              bottomRight: Radius.circular(36),
            );

            VoidCallback tap(int index) => () {
              AppHaptics.tabSwitch();
              onTap(index);
            };

            Widget gap() => AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              width: gapSize,
            );

            // One of the tabs sharing an unselected section.
            Widget part(int index, {required bool showLabel}) => Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: tap(index),
                child: Container(
                  height: double.infinity,
                  alignment: Alignment.center,
                  child: item(index, showLabel: showLabel),
                ),
              ),
            );

            // The selected tab gets a section of its own; the tabs before
            // it share one section and the tabs after it another. A lone
            // unselected tab stands in its own section.
            final before = [for (int i = 0; i < selected; i++) i];
            final after = [for (int i = selected + 1; i < order.length; i++) i];
            final bool hasBefore = before.isNotEmpty;
            final bool hasAfter = after.isNotEmpty;
            Widget group(
              List<int> tabs, {
              required String heroTag,
              required BorderRadius radius,
              bool leftBorder = false,
              bool rightBorder = false,
            }) {
              if (tabs.length == 1) {
                return PremiumSection(
                  flex: 3,
                  heroTag: heroTag,
                  isSelected: false,
                  useBlur: useBlur,
                  keepSurfaceOnDisableBlur: true,
                  onTap: tap(tabs.single),
                  borderRadius: radius,
                  child: item(tabs.single),
                );
              }
              return PremiumSection(
                flex: 3 * tabs.length,
                heroTag: heroTag,
                isSelected: false,
                showLeftBorder: leftBorder,
                showRightBorder: rightBorder,
                showShadow: false,
                useBlur: useBlur,
                keepSurfaceOnDisableBlur: true,
                borderRadius: radius,
                child: Row(
                  children: [
                    for (final i in tabs) part(i, showLabel: tabs.length < 3),
                  ],
                ),
              );
            }

            final List<Widget> children = [
              if (hasBefore) ...[
                group(
                  before,
                  heroTag: 'nav_morph_1',
                  radius: leftEnd,
                  rightBorder: true,
                ),
                gap(),
              ],
              PremiumSection(
                flex: 3,
                heroTag: 'nav_morph_2',
                isSelected: true,
                useBlur: useBlur,
                keepSurfaceOnDisableBlur: true,
                onTap: tap(selected),
                borderRadius: !hasBefore && !hasAfter
                    ? BorderRadius.circular(36)
                    : !hasBefore
                    ? leftEnd
                    : !hasAfter
                    ? rightEnd
                    : BorderRadius.circular(12),
                child: item(selected),
              ),
              if (hasAfter) ...[
                gap(),
                group(
                  after,
                  heroTag: 'nav_morph_3',
                  radius: rightEnd,
                  leftBorder: true,
                ),
              ],
            ];

            return BackdropGroup(child: Row(children: children));
          },
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String? iconPath;
  final IconData? icon;
  final bool showLabel;
  final String label;
  final bool isSelected;
  final Color accentColor;
  final double iconSize;
  final double fontSize;

  const _NavItem({
    super.key,
    required this.iconPath,
    this.icon,
    this.showLabel = true,
    required this.label,
    required this.isSelected,
    required this.accentColor,
    required this.iconSize,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final inactiveColor = Colors.white.withOpacity(0.4);
    final targetColor = isSelected ? accentColor : inactiveColor;

    final Widget row = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedScale(
          scale: isSelected ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: targetColor),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (context, color, child) {
              if (iconPath == null) {
                return Icon(
                  icon,
                  size: iconSize,
                  color: color ?? inactiveColor,
                );
              }
              return SvgPicture.asset(
                iconPath!,
                colorFilter: ColorFilter.mode(
                  color ?? inactiveColor,
                  BlendMode.srcIn,
                ),
                width: iconSize,
                height: iconSize,
              );
            },
          ),
        ),
        if (showLabel) const SizedBox(width: 8),
        if (showLabel)
          Flexible(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              style: AppFonts.jostStyle(
                textStyle: const TextStyle(inherit: false),
                color: targetColor,
                fontSize: fontSize,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.2,
              ),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
      ],
    );
    // Icon-only tabs still say what they are.
    return showLabel
        ? row
        : Semantics(
            button: true,
            selected: isSelected,
            label: label,
            child: Tooltip(message: label, child: row),
          );
  }
}
