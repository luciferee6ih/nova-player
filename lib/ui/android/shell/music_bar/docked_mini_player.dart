import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/core/providers/player_expand_provider.dart';
import 'package:nova_player/core/theme/cover_tint.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

/// The mini player as the middle piece of the collapsed tab bar (1.5): a
/// glass capsule with the cover, the title and play/pause, between the
/// round current-tab button and the round Search button. A tap opens the
/// player; the button plays or pauses.
///
/// Cheap: solid glass on slower phones (LiquidGlass follows the glass
/// quality), a 34 px cover decoded at its size, and only the title and the
/// play state are watched (no position).
class DockedMiniPlayer extends ConsumerWidget {
  const DockedMiniPlayer({super.key, this.onOpen});

  /// Called before the player opens (the shell grows the bar back).
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song = ref.watch(playbackProvider.select((s) => s.currentSong));
    final bool playing = ref.watch(playbackProvider.select((s) => s.isPlaying));
    if (song == null) return const SizedBox.shrink();
    final colors = GlassColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final art = song.artPath;
    final bool network = art != null && art.startsWith('http');
    return RepaintBoundary(
      child: LiquidGlass.capsule(
        key: const ValueKey('docked_mini_player'),
        child: Semantics(
          button: true,
          label: song.title,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              AppHaptics.light();
              onOpen?.call();
              ref.read(playerOpenTriggerProvider.notifier).bump();
            },
            child: LayoutBuilder(
              builder: (context, box) {
                final double h = box.maxHeight;
                final double thumb = (h - 14).clamp(24.0, 40.0);
                return Padding(
                  padding: const EdgeInsetsDirectional.only(start: 7, end: 4),
                  child: Row(
                    children: [
                      ClipOval(
                        child: SizedBox.square(
                          dimension: thumb,
                          child: art == null
                              ? ColoredBox(
                                  color: colors.onGlass.withValues(alpha: 0.12),
                                )
                              : OptimizedImage(
                                  imagePath: network ? null : art,
                                  imageUrl: network ? art : null,
                                  width: thumb,
                                  height: thumb,
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          song.title,
                          key: const ValueKey('docked_mini_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onGlass,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: playing ? l10n.pause : l10n.play,
                        excludeSemantics: true,
                        child: GestureDetector(
                          key: const ValueKey('docked_mini_play'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            AppHaptics.playPause();
                            ref.read(playbackProvider.notifier).togglePlay();
                          },
                          child: SizedBox(
                            width: h,
                            height: h,
                            child: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 26,
                              // The cover's accent with the app-wide tint on.
                              color: CoverTint.accentOf(
                                context,
                                colors.onGlass,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
