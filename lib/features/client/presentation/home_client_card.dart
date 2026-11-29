// Home shortcut to the v2 Client tab and Top of the week, so the online
// side of NOVA is visible on the first open.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/providers/navigation_provider.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';

import 'client_widgets.dart';

class HomeClientCard extends ConsumerWidget {
  const HomeClientCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final starsOn = ref.watch(starsEnabledProvider);
    void openClient() {
      AppHaptics.light();
      ref.read(appNavigationProvider.notifier).setItem(NavItem.client);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('home_client_card'),
          onTap: openClient,
          borderRadius: BorderRadius.circular(24),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  kClientGreen.withValues(alpha: 0.30),
                  const Color(0xFF141414),
                ],
              ),
              border: Border.all(color: kClientGreen.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 20,
                      backgroundColor: kClientGreen,
                      child: Icon(
                        LucideIcons.radioTower,
                        color: Colors.black,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.sectionClient,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jostStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: const ShapeDecoration(
                        color: kClientGreen,
                        shape: StadiumBorder(),
                      ),
                      child: Text(
                        l10n.homeClientCardBadge,
                        style: AppFonts.jostStyle(
                          color: Colors.black,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.homeClientCardDesc,
                  style: AppFonts.jostStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('home_client_open'),
                      onPressed: openClient,
                      style: FilledButton.styleFrom(
                        backgroundColor: kClientGreen,
                        foregroundColor: Colors.black,
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(LucideIcons.circlePlay, size: 18),
                      label: Text(
                        l10n.homeClientCardOpen,
                        style: AppFonts.jostStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (starsOn)
                      OutlinedButton.icon(
                        key: const ValueKey('home_top_week'),
                        onPressed: () {
                          AppHaptics.light();
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const TopWeekScreen(),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        icon: const Icon(
                          Icons.auto_awesome,
                          size: 17,
                          color: kWeeklyStarColor,
                        ),
                        label: Text(
                          l10n.topWeekTitle,
                          style: AppFonts.jostStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
