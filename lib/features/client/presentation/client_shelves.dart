// Shelves of the Client pages, organised like a streaming home: a paged
// grid of song rows ("Quick picks", "Trending today"), rows of square
// cards (playlists, albums, mixes) and big colored mood cards.
//
// Every shelf is a horizontal lazy list with a fixed item extent (no
// layout of off-screen items, no intrinsic sizing) and each card is its
// own RepaintBoundary, so scrolling a shelf only moves layers.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

import 'client_widgets.dart';

/// Height of one row in [ClientQuickGrid] (the 50 px art plus padding).
const double kClientQuickRowHeight = 62;

/// A horizontally scrolled grid of song rows, [rows] per column; the next
/// column peeks in at the edge so it reads as "swipe for more".
class ClientQuickGrid extends StatelessWidget {
  const ClientQuickGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.rows = 4,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final int rows;

  @override
  Widget build(BuildContext context) {
    if (itemCount <= 0) return const SizedBox.shrink();
    final int shownRows = itemCount < rows ? itemCount : rows;
    final int columns = (itemCount / rows).ceil();
    return LayoutBuilder(
      builder: (context, box) {
        // One column fills the width when there is only one; otherwise
        // 86 % so the next one shows.
        final double columnWidth = columns == 1
            ? box.maxWidth
            : (box.maxWidth * 0.86).clamp(240.0, 440.0);
        return SizedBox(
          height: shownRows * kClientQuickRowHeight,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemExtent: columnWidth,
            itemCount: columns,
            itemBuilder: (context, column) => Column(
              children: [
                for (int r = 0; r < rows; r++)
                  if (column * rows + r < itemCount)
                    SizedBox(
                      height: kClientQuickRowHeight,
                      child: itemBuilder(context, column * rows + r),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One card of a [ClientCardShelf].
@immutable
class ClientCardData {
  const ClientCardData({
    required this.title,
    this.subtitle,
    this.artworkUrl,
    this.artworkPath,
    this.rank,
    this.icon = LucideIcons.listMusic,
    this.round = false,
  });

  final String title;
  final String? subtitle;
  final String? artworkUrl;
  final String? artworkPath;

  /// Position badge on the art (charts).
  final int? rank;

  /// Shown on the empty art.
  final IconData icon;

  /// Round art (artists).
  final bool round;
}

/// A row of square cards: playlists, albums, mixes, trending titles.
class ClientCardShelf extends StatelessWidget {
  const ClientCardShelf({
    super.key,
    required this.cards,
    required this.onTap,
    this.keyPrefix = 'client_card',
    this.cardWidth = 128,
    this.loadingIndex,
  });

  final List<ClientCardData> cards;
  final ValueChanged<int> onTap;
  final String keyPrefix;
  final double cardWidth;

  /// Card showing a spinner (its stream is being resolved).
  final int? loadingIndex;

  static const double gap = 12;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: cardWidth + 54,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16 - gap / 2),
        itemExtent: cardWidth + gap,
        itemCount: cards.length,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: gap / 2),
          child: ClientSquareCard(
            key: ValueKey('${keyPrefix}_$i'),
            data: cards[i],
            size: cardWidth,
            loading: loadingIndex == i,
            onTap: () => onTap(i),
          ),
        ),
      ),
    );
  }
}

class ClientSquareCard extends StatelessWidget {
  const ClientSquareCard({
    super.key,
    required this.data,
    required this.size,
    required this.onTap,
    this.loading = false,
  });

  final ClientCardData data;
  final double size;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final radius = data.round
        ? BorderRadius.circular(size / 2)
        : BorderRadius.circular(UiUtils.artCorner(10));
    final hasArt =
        (data.artworkUrl != null && data.artworkUrl!.isNotEmpty) ||
        (data.artworkPath != null && data.artworkPath!.isNotEmpty);
    return RepaintBoundary(
      child: InkWell(
        onTap: loading ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: data.round
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasArt)
                    OptimizedImage(
                      imageUrl: data.artworkUrl,
                      imagePath: data.artworkPath,
                      width: size,
                      height: size,
                      cacheWidth: (size * dpr).round(),
                      cacheHeight: (size * dpr).round(),
                      borderRadius: radius,
                    )
                  else
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: kClientSurface,
                        borderRadius: radius,
                      ),
                      child: Center(
                        child: Icon(data.icon, color: kClientGreen, size: 40),
                      ),
                    ),
                  if (data.rank != null)
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: _RankBadge(rank: data.rank!),
                    ),
                  if (loading)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: radius,
                      ),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: kClientGreen,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 7),
            Text(
              data.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: data.round ? TextAlign.center : TextAlign.start,
              style: AppFonts.jostStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (data.subtitle != null && data.subtitle!.trim().isNotEmpty)
              Text(
                data.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: data.round ? TextAlign.center : TextAlign.start,
                style: AppFonts.jostStyle(color: Colors.white54, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});
  final int rank;

  @override
  Widget build(BuildContext context) {
    final color = rank >= 1 && rank <= 3
        ? kClientRankColors[rank - 1]
        : Colors.white;
    return Container(
      constraints: const BoxConstraints(minWidth: 26),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: ShapeDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        shape: const StadiumBorder(),
      ),
      child: Text(
        '$rank',
        textAlign: TextAlign.center,
        style: AppFonts.jostStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// A big colored mood card (icon in the middle, label under it).
@immutable
class ClientMoodCardData {
  const ClientMoodCardData({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;
}

class ClientMoodShelf extends StatelessWidget {
  const ClientMoodShelf({
    super.key,
    required this.moods,
    required this.onTap,
    this.cardWidth = 116,
    this.keyPrefix = 'client_mood_card',
  });

  final List<ClientMoodCardData> moods;
  final ValueChanged<int> onTap;
  final double cardWidth;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: cardWidth + 34,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemExtent: cardWidth + 12,
        itemCount: moods.length,
        itemBuilder: (context, i) {
          final m = moods[i];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: RepaintBoundary(
              child: InkWell(
                key: ValueKey('${keyPrefix}_$i'),
                onTap: () => onTap(i),
                borderRadius: BorderRadius.circular(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox.square(
                      dimension: cardWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: m.color,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: Icon(
                            m.icon,
                            size: cardWidth * 0.36,
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      m.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jostStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Placeholder for a loading card shelf.
class ClientCardShelfSkeleton extends StatelessWidget {
  const ClientCardShelfSkeleton({super.key, this.cardWidth = 128});
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final fill = Colors.white.withValues(alpha: 0.06);
    return SizedBox(
      height: cardWidth + 54,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemExtent: cardWidth + 12,
        itemCount: 4,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: cardWidth,
                height: cardWidth,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: cardWidth * 0.7,
                height: 12,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
