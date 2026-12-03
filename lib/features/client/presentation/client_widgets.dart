// Building blocks of the Client tab: v2 green chips, section headers and
// the playable track row.

import 'package:flutter/material.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/theme/nova_colors.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';
import '../data/models/client_models.dart';

/// NOVA v2 green (BitChord / Spotify accent); the same as [kNovaGreen].
const Color kClientGreen = kNovaGreen;

/// Card / field fill of the v2 screens.
const Color kClientSurface = Color(0xFF181818);

const List<Color> kClientRankColors = [
  Color(0xFFFFD54A), // gold
  Color(0xFFD8D8D8), // silver
  Color(0xFFE0A458), // bronze
];

/// Two-way source switch (YouTube Music / Spotify), a dark pill whose
/// selected half turns green.
class ClientSourceSwitch extends StatelessWidget {
  const ClientSourceSwitch({
    super.key,
    required this.labels,
    required this.icons,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final List<IconData> icons;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    // 1.4: a glass segmented track (solid face: it scrolls with the page)
    // with the selected source in NOVA green.
    return SizedBox(
      height: 44,
      child: LiquidGlass.capsule(
        shadow: false,
        quality: GlassQuality.solid,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (int i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  child: GestureDetector(
                    key: ValueKey('client_source_$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelected(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: i == selected
                            ? kClientGreen
                            : Colors.transparent,
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icons[i],
                            size: 16,
                            color: i == selected
                                ? Colors.black
                                : Colors.white70,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.jostStyle(
                                color: i == selected
                                    ? Colors.black
                                    : Colors.white70,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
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

/// A small rounded chip; green outline and tint when selected.
class ClientChip extends StatelessWidget {
  const ClientChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      // 1.4: solid glass chip (it scrolls), the selected one NOVA green.
      child: GlassPressable(
        onTap: onTap,
        child: LiquidGlass.capsule(
          shadow: false,
          quality: GlassQuality.solid,
          tint: selected ? kClientGreen : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: selected ? Colors.black : Colors.white70,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppFonts.jostStyle(
                  color: selected ? Colors.black : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section title with an optional trailing action ("See all").
class ClientSectionHeader extends StatelessWidget {
  const ClientSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.action,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 12, 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: iconColor ?? kClientGreen),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jostStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: kClientGreen),
              child: Text(
                action!,
                style: AppFonts.jostStyle(
                  color: kClientGreen,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One playable row: rank (optional), artwork, title, subtitle, trailing.
class ClientTrackRow extends StatelessWidget {
  const ClientTrackRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.artworkUrl,
    this.artworkPath,
    this.rank,
    this.badge,
    this.trailing,
    this.loading = false,
    this.playing = false,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String? artworkUrl;
  final String? artworkPath;
  final int? rank;

  /// Small label after the subtitle (e.g. "On your phone").
  final String? badge;
  final Widget? trailing;
  final bool loading;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final rankColor = rank != null && rank! >= 1 && rank! <= 3
        ? kClientRankColors[rank! - 1]
        : null;
    return RepaintBoundary(
      child: InkWell(
        onTap: loading ? null : onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
          child: Row(
            children: [
              if (rank != null)
                SizedBox(
                  width: 30,
                  child: Text(
                    '$rank',
                    textAlign: TextAlign.center,
                    style: AppFonts.jostStyle(
                      color: rankColor ?? Colors.white.withValues(alpha: 0.4),
                      fontSize: rankColor != null ? 17 : 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (rank != null) const SizedBox(width: 6),
              SizedBox.square(
                dimension: 50,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OptimizedImage(
                      imageUrl: artworkUrl,
                      imagePath: artworkPath,
                      width: 50,
                      height: 50,
                      cacheWidth: (50 * dpr).round(),
                      cacheHeight: (50 * dpr).round(),
                      borderRadius: BorderRadius.circular(UiUtils.artCorner(8)),
                    ),
                    if (loading || playing)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(
                            UiUtils.artCorner(8),
                          ),
                        ),
                        child: Center(
                          child: loading
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: kClientGreen,
                                  ),
                                )
                              : const Icon(
                                  Icons.graphic_eq_rounded,
                                  color: kClientGreen,
                                  size: 22,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jostStyle(
                        color: playing ? kClientGreen : Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (badge != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: ShapeDecoration(
                              color: kClientGreen.withValues(alpha: 0.15),
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              badge!,
                              style: AppFonts.jostStyle(
                                color: kClientGreen,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jostStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder rows while a section loads.
class ClientRowsSkeleton extends StatelessWidget {
  const ClientRowsSkeleton({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) {
    final fill = Colors.white.withValues(alpha: 0.06);
    return Column(
      children: [
        for (int i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(height: 12, width: 160, color: fill),
                      const SizedBox(height: 8),
                      Container(height: 10, width: 100, color: fill),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A message inside a section (error, empty, offline) with an optional
/// action button.
class ClientInlineMessage extends StatelessWidget {
  const ClientInlineMessage({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: kClientSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.white54),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: AppFonts.jostStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: kClientGreen),
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

/// A horizontal shelf of playlist cards (artwork, title, subtitle).
class ClientPlaylistShelf extends StatelessWidget {
  const ClientPlaylistShelf({
    super.key,
    required this.playlists,
    required this.onOpen,
    this.keyPrefix = 'playlist',
  });

  final List<ClientPlaylist> playlists;
  final ValueChanged<ClientPlaylist> onOpen;

  /// Prefix of each card's key (`<prefix>_<index>`), for tests.
  final String keyPrefix;

  static const double cardWidth = 128;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: cardWidth + 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: playlists.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => ClientPlaylistCard(
          key: ValueKey('${keyPrefix}_$i'),
          playlist: playlists[i],
          onTap: () => onOpen(playlists[i]),
        ),
      ),
    );
  }
}

class ClientPlaylistCard extends StatelessWidget {
  const ClientPlaylistCard({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final ClientPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    const double w = ClientPlaylistShelf.cardWidth;
    final subtitle = playlist.owner ?? playlist.subtitle;
    return RepaintBoundary(
      child: SizedBox(
        width: w,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox.square(
                dimension: w,
                child: playlist.artworkUrl == null
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: kClientSurface,
                          borderRadius: BorderRadius.circular(
                            UiUtils.artCorner(10),
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.queue_music_rounded,
                            color: kClientGreen,
                            size: 40,
                          ),
                        ),
                      )
                    : OptimizedImage(
                        imageUrl: playlist.artworkUrl,
                        width: w,
                        height: w,
                        cacheWidth: (w * dpr).round(),
                        cacheHeight: (w * dpr).round(),
                        borderRadius: BorderRadius.circular(
                          UiUtils.artCorner(10),
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                playlist.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jostStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle != null && subtitle.trim().isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: Colors.white54,
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A colored tile of the Explore grid (a mood, a genre).
class ClientTile extends StatelessWidget {
  const ClientTile({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Color.alphaBlend(color.withValues(alpha: 0.30), kClientSurface),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 10, 0),
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: color, width: 4),
            ),
          ),
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (icon != null)
                Icon(
                  icon,
                  size: 18,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
