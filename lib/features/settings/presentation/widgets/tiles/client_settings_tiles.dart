// Settings > Network > NOVA Client: Connect Spotify and Top of the week.
// The same pages open from the Client tab.

import 'package:nova_player/core/theme/nova_ink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/features/client/presentation/spotify_connect_page.dart';
import 'package:nova_player/features/client/providers/spotify_connect_providers.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';

void _push(BuildContext context, Widget page) {
  AppHaptics.light();
  Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(builder: (_) => page));
}

Widget _chevron() => Icon(
  LucideIcons.chevronRightDir,
  color: NovaInk.fg.withValues(alpha: 0.4),
  size: 18,
);

class SpotifyConnectTile extends ConsumerWidget {
  const SpotifyConnectTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final name = ref.watch(
      spotifyConnectProvider.select((s) => s.profile?.displayName),
    );
    return ListTile(
      key: const Key('spotify_connect_tile'),
      leading: const Icon(LucideIcons.music2),
      title: Text(
        l10n.spotifyConnectTitle,
        style: AppFonts.settingsStyle(
          color: NovaInk.fg,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        name == null
            ? l10n.spotifyConnectTileDesc
            : l10n.spotifyConnectTileConnected(name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.settingsStyle(color: NovaInk.fg54, fontSize: 12),
      ),
      trailing: _chevron(),
      onTap: () => _push(context, const SpotifyConnectPage()),
    );
  }
}

/// Hidden (zero size) when NOVA_API_BASE is not set.
class TopWeekTile extends ConsumerWidget {
  const TopWeekTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(starsEnabledProvider)) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      key: const Key('top_week_tile'),
      leading: const Icon(Icons.auto_awesome, color: kWeeklyStarColor),
      title: Text(
        l10n.topWeekTitle,
        style: AppFonts.settingsStyle(
          color: NovaInk.fg,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        l10n.topWeekDesc,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.settingsStyle(color: NovaInk.fg54, fontSize: 12),
      ),
      trailing: _chevron(),
      onTap: () => _push(context, const TopWeekScreen()),
    );
  }
}
