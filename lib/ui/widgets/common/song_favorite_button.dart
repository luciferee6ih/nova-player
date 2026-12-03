import 'package:nova_player/core/theme/nova_ink.dart';
import 'package:isar_community/isar.dart';
import 'package:nova_player/core/utils/ui_utils.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:nova_player/core/theme/app_assets.dart';
import 'package:nova_player/core/services/storage/db_service.dart';
import 'package:nova_player/core/utils/l10n.dart';
import 'package:nova_player/features/library/presentation/providers/library/library_notifier.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';

final _favoriteByPathProvider = StreamProvider.autoDispose.family<bool, String>(
  (ref, path) => DbService.isar.songs
      .filter()
      .pathEqualTo(path)
      .watch(fireImmediately: true)
      .map((matches) => matches.isNotEmpty && matches.first.isFavorite),
);

class SongFavoriteButton extends ConsumerWidget {
  const SongFavoriteButton({super.key, required this.song});

  final Song song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCurrent = ref.watch(
      playbackProvider.select((s) => s.currentSong?.path == song.path),
    );
    final currentFav = isCurrent
        ? ref.watch(playbackProvider.select((s) => s.currentSong?.isFavorite))
        : null;
    final favorite =
        currentFav ??
        ref.watch(_favoriteByPathProvider(song.path)).value ??
        song.isFavorite;
    // Linux keeps its original red heart; Android uses a star.
    if (UiUtils.isDesktop) {
      return IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: context.l10n.toggleFavorite,
        icon: SvgPicture.asset(
          favorite ? AppAssets.desktopLiked : AppAssets.desktopLike,
          width: 16,
          height: 16,
          colorFilter: ColorFilter.mode(
            favorite ? Colors.red : NovaInk.fg54,
            BlendMode.srcIn,
          ),
        ),
        onPressed: () => _toggle(ref),
      );
    }
    return IconButton(
      tooltip: context.l10n.toggleFavorite,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 36),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(
        favorite ? Icons.star_rounded : Icons.star_outline_rounded,
        size: 18,
        color: favorite
            ? Theme.of(context).colorScheme.primary
            : NovaInk.fg.withValues(alpha: 0.5),
      ),
      onPressed: () => _toggle(ref),
    );
  }

  void _toggle(WidgetRef ref) {
    if (ref.read(playbackProvider).currentSong?.path == song.path) {
      ref.read(playbackProvider.notifier).toggleFavorite();
    } else {
      ref.read(libraryProvider.notifier).toggleFavorite(song);
    }
  }
}
