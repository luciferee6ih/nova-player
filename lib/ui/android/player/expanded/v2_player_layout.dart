// NOVA v2 Now Playing (BitChord style): large artwork, title and artist
// with the weekly star, a green seek bar and the full transport row
// (shuffle / previous / play / next / repeat), plus a glass "more" sheet.
//
// It replaces only the classic portrait body (AndroidExpandedPlayer keeps
// the shell: drag to close, Fluid Player expand/collapse, back handling).
// Settings > Appearance > Player style switches back to the classic player.

import 'package:nova_player/ui/android/player/expanded/pause_shrink.dart';
import 'package:nova_player/ui/widgets/player/seek_wave.dart';
import 'package:nova_player/core/perf/live_blur.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/providers/player_expand_provider.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/player/presentation/widgets/lyrics_offset_sheet.dart';
import 'package:nova_player/features/player/presentation/widgets/sleep_timer_sheet.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/shell/music_bar/fluid_player_motion.dart';
import 'package:nova_player/core/motion/app_routes.dart';
import 'package:nova_player/features/client/config/client_gate.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/playback/client_playback.dart';
import 'package:nova_player/features/client/presentation/client_play_feedback.dart';
import 'package:nova_player/ui/android/player/equalizer/android_equalizer_screen.dart';
import 'package:nova_player/ui/android/shell/blurred_background_art.dart';
import 'package:nova_player/ui/widgets/player/beat_glass/beat_glass_background.dart';
import 'quality_details_sheet.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

import 'player_style_picker.dart';
import 'position_reporter.dart';

/// NOVA v2 green.
const Color kV2Green = Color(0xFF1ED760);

/// The weekly-star track for whatever is playing: `yt:` for online songs,
/// the `lc:` hash for local files.
StarTrack v2StarTrackFor(Song song) {
  final videoId = OnlineStreamHook.videoIdOf(song);
  if (videoId != null) {
    return StarTrack.youtube(
      videoId: videoId,
      title: song.title,
      artist: song.artist ?? '',
      artwork: song.artPath,
    );
  }
  return starTrackForSong(song);
}

class V2PlayerLayout extends ConsumerStatefulWidget {
  const V2PlayerLayout({
    super.key,
    required this.song,
    required this.playerRootKey,
    required this.enableSlide,
    required this.fadeWithSlide,
    required this.onCollapse,
    required this.onShowLyrics,
    required this.onShowQueue,
    required this.onShowOptions,
  });

  final Song song;
  final GlobalKey playerRootKey;
  final bool enableSlide;
  final Widget Function(Widget child, FluidSectionMotion motion) fadeWithSlide;
  final VoidCallback onCollapse;
  final VoidCallback onShowLyrics;
  final VoidCallback onShowQueue;

  /// The full song options sheet (edit, add to playlist, delete...).
  final VoidCallback onShowOptions;

  @override
  ConsumerState<V2PlayerLayout> createState() => _V2PlayerLayoutState();
}

class _V2PlayerLayoutState extends ConsumerState<V2PlayerLayout> {
  Playback get _playback => ref.read(playbackProvider.notifier);

  // Skip after the tap frame is drawn so the press feedback doesn't drop
  // frames to the song-change rebuild (same as the classic player).
  void _afterThisFrame(VoidCallback action) {
    SchedulerBinding.instance.endOfFrame.then((_) {
      if (mounted) action();
    });
  }

  void _openMore() {
    AppHaptics.light();
    showV2MoreSheet(
      context: context,
      song: widget.song,
      onShowLyrics: widget.onShowLyrics,
      onShowQueue: widget.onShowQueue,
      onShowOptions: widget.onShowOptions,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final song = widget.song;
    final fade = widget.fadeWithSlide;
    final accent = ref.watch(settingsProvider.select((s) => s.accent));
    final online = OnlineStreamHook.isOnline(song);

    return LayoutBuilder(
      builder: (context, box) {
        final double w = box.maxWidth;
        final double h = box.maxHeight;
        final EdgeInsets pad = MediaQuery.paddingOf(context);
        // The art takes what the fixed parts leave, square, at most the
        // width minus the side margins.
        const double side = 24;
        const double fixedBelow = 330;
        final double artSize = math.max(
          120.0,
          math.min(w - side * 2, h - pad.top - pad.bottom - 64 - fixedBelow),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            fade(
              _V2Backdrop(song: song, accent: accent),
              FluidSectionMotion.backgroundFill,
            ),
            SafeArea(
              child: Column(
                children: [
                  fade(
                    _TopBar(
                      title: l10n.nowPlaying,
                      subtitle: online ? l10n.playerLiveStream : null,
                      collapseTooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonTooltip,
                      moreTooltip: l10n.playerMore,
                      onCollapse: () {
                        AppHaptics.light();
                        widget.onCollapse();
                      },
                      onMore: _openMore,
                    ),
                    FluidSectionMotion.topBar,
                  ),
                  Expanded(
                    child: Center(
                      child: PositionReporter(
                        ancestorKey: widget.playerRootKey,
                        onPositionChanged: (rect) => ref
                            .read(playerArtworkRectProvider.notifier)
                            .set(rect),
                        child: GestureDetector(
                          onTap: widget.onShowLyrics,
                          // Hold ~3 s on the art: the player style picker
                          // (as on the classic and styled players).
                          child: HoldForPlayerStyles(
                            onLongPress: widget.onShowOptions,
                            child: PauseShrink(
                              child: _Artwork(song: song, size: artSize),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: side),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        fade(
                          _TitleRow(song: song),
                          FluidSectionMotion.songInfo,
                        ),
                        const SizedBox(height: 14),
                        fade(const _V2SeekBar(), FluidSectionMotion.seekBar),
                        const SizedBox(height: 10),
                        fade(
                          _TransportRow(
                            onShuffle: () {
                              AppHaptics.selection();
                              _playback.toggleShuffle();
                            },
                            onPrevious: () {
                              AppHaptics.light();
                              _afterThisFrame(() => _playback.skipPrevious());
                            },
                            onPlayPause: () {
                              AppHaptics.playPause();
                              _playback.togglePlay();
                            },
                            onNext: () {
                              AppHaptics.light();
                              _afterThisFrame(() => _playback.skipNext());
                            },
                            onRepeat: () {
                              AppHaptics.selection();
                              _playback.nextRepeatMode();
                            },
                          ),
                          FluidSectionMotion.transportRow,
                        ),
                        const SizedBox(height: 14),
                        fade(
                          _UtilityRow(
                            onLyrics: widget.onShowLyrics,
                            onQueue: widget.onShowQueue,
                            onMore: _openMore,
                          ),
                          FluidSectionMotion.utilityRow,
                        ),
                        const SizedBox(height: 12),
                      ],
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

/// The v2 player's background: Beat Glass when it is the chosen player
/// background, else the cover blurred full-screen under a dark veil (as the
/// classic player draws it), else the accent gradient. With Reduce effects
/// (slower phones) it is always the plain gradient: no blur, no decode.
class _V2Backdrop extends ConsumerWidget {
  const _V2Backdrop({required this.song, required this.accent});
  final Song song;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (reduce, beatGlass) = ref.watch(
      novaFeatureSettingsProvider.select(
        (s) => (s.reduceEffectsActive, s.beatGlass),
      ),
    );
    final darkness = ref.watch(
      settingsProvider.select(
        (s) => s.musicDarkness.isNaN ? 0.62 : s.musicDarkness,
      ),
    );
    if (beatGlass) {
      // Beat Glass has its own still frame for Reduce effects.
      return RepaintBoundary(
        child: BeatGlassBackground(
          key: const ValueKey('v2_beat_glass'),
          artPath: song.artPath,
          darkness: darkness,
        ),
      );
    }
    final art = song.artPath;
    if (reduce || art == null || art.isEmpty) {
      return _V2Background(accent: accent);
    }
    return RepaintBoundary(
      child: Stack(
        key: const ValueKey('v2_blurred_art'),
        fit: StackFit.expand,
        children: [
          BlurredBackgroundArt(song: song, zoom: 1.08),
          ColoredBox(
            color: Colors.black.withValues(
              alpha: darkness.clamp(0.45, 0.85).toDouble(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Accent glow fading into near-black: no blur, no image decode.
class _V2Background extends StatelessWidget {
  const _V2Background({required this.accent});
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(accent, Colors.black, 0.45)!,
            const Color(0xFF121212),
            Colors.black,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.subtitle,
    required this.collapseTooltip,
    required this.moreTooltip,
    required this.onCollapse,
    required this.onMore,
  });

  final String title;
  final String? subtitle;
  final String collapseTooltip;
  final String moreTooltip;
  final VoidCallback onCollapse;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    // iOS 26: glass buttons floating over the art, a grabber in the middle.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(
        children: [
          GlassIconButton(
            key: const ValueKey('v2_player_collapse'),
            tooltip: collapseTooltip,
            onPressed: onCollapse,
            icon: LucideIcons.chevronDown,
            iconSize: 24,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle ?? title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: subtitle != null
                        ? kV2Green
                        : Colors.white.withValues(alpha: 0.7),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          GlassIconButton(
            key: const ValueKey('v2_player_more'),
            tooltip: moreTooltip,
            onPressed: onMore,
            icon: LucideIcons.ellipsis,
            iconSize: 22,
          ),
        ],
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.song, required this.size});
  final Song song;
  final double size;

  @override
  Widget build(BuildContext context) {
    final art = song.artPath;
    final bool network = art != null && art.startsWith('http');
    final int cache = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return RepaintBoundary(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(UiUtils.artCorner(22)),
          // A soft, wide shade under the art (a tight dark one read as a
          // hard edge on bright covers).
          boxShadow: const [
            BoxShadow(
              color: Color(0x38000000),
              blurRadius: 56,
              spreadRadius: -14,
              offset: Offset(0, 22),
            ),
          ],
        ),
        child: OptimizedImage(
          key: ValueKey(art),
          imagePath: network ? null : art,
          imageUrl: network ? art : null,
          width: size,
          height: size,
          cacheWidth: cache,
          cacheHeight: cache,
          borderRadius: BorderRadius.circular(UiUtils.artCorner(22)),
        ),
      ),
    );
  }
}

class _TitleRow extends ConsumerWidget {
  const _TitleRow({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jostStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                song.artist ?? l10n.unknownArtist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jostStyle(
                  color: Colors.white.withValues(alpha: 0.62),
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        if (ref.watch(starsEnabledProvider))
          _GlassCircle(
            child: WeeklyStarButton(
              key: ValueKey(('v2_star', song.path)),
              track: v2StarTrackFor(song),
              size: 22,
              dimension: 44,
              idleColor: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        if (!OnlineStreamHook.isOnline(song)) ...[
          const SizedBox(width: 10),
          _GlassCircle(child: _FavoriteToggle(song: song)),
        ],
      ],
    );
  }
}

/// A 44 px Liquid Glass circle behind a player action.
class _GlassCircle extends StatelessWidget {
  const _GlassCircle({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 44,
    child: LiquidGlass(
      borderRadius: BorderRadius.circular(22),
      shadow: false,
      child: Center(child: child),
    ),
  );
}

/// Heart for library songs (online songs are not in the database).
class _FavoriteToggle extends ConsumerWidget {
  const _FavoriteToggle({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fav = ref.watch(
      playbackProvider.select((s) => s.currentSong?.isFavorite ?? false),
    );
    return IconButton(
      key: const ValueKey('v2_player_favorite'),
      onPressed: () {
        AppHaptics.medium();
        ref.read(playbackProvider.notifier).toggleFavorite();
      },
      icon: Icon(
        fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: fav ? kV2Green : Colors.white.withValues(alpha: 0.8),
        size: 26,
      ),
    );
  }
}

/// Green seek bar with a round thumb; elapsed left, total right in every
/// language (times laid out left to right, or "07:37" reads "73:70" in RTL).
class _V2SeekBar extends ConsumerStatefulWidget {
  const _V2SeekBar();

  @override
  ConsumerState<_V2SeekBar> createState() => _V2SeekBarState();
}

class _V2SeekBarState extends ConsumerState<_V2SeekBar> {
  double? _drag;

  void _start(double f) {
    ref.read(playbackProvider.notifier).startScrubbing();
    setState(() => _drag = f);
  }

  void _end() {
    final f = _drag;
    final playback = ref.read(playbackProvider.notifier);
    if (f != null) playback.seek(ref.read(playbackProvider).duration * f);
    playback.stopScrubbing();
    setState(() => _drag = null);
  }

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(playbackProvider.select((p) => p.position));
    final duration = ref.watch(playbackProvider.select((p) => p.duration));
    final ms = duration.inMilliseconds;
    final f =
        _drag ??
        (ms <= 0 ? 0.0 : (position.inMilliseconds / ms).clamp(0.0, 1.0));
    final shown = _drag != null ? duration * _drag! : position;
    final timeStyle = TextStyle(
      fontFamily: 'DM Sans',
      fontSize: 12.5,
      color: Colors.white.withValues(alpha: 0.6),
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          SizedBox(
            height: 28,
            child: LayoutBuilder(
              builder: (context, box) {
                double at(Offset p) => (p.dx / box.maxWidth).clamp(0.0, 1.0);
                final double x = box.maxWidth * f;
                return GestureDetector(
                  key: const ValueKey('v2_seek_bar'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    AppHaptics.light();
                    ref
                        .read(playbackProvider.notifier)
                        .seek(duration * at(d.localPosition));
                  },
                  onHorizontalDragStart: (d) => _start(at(d.localPosition)),
                  onHorizontalDragUpdate: (d) =>
                      setState(() => _drag = at(d.localPosition)),
                  onHorizontalDragEnd: (_) => _end(),
                  onHorizontalDragCancel: _end,
                  // iOS 26: a white capsule that thickens under the
                  // finger, no thumb.
                  child: SeekWave(
                    fraction: f,
                    fill: Colors.white.withValues(
                      alpha: _drag != null ? 1 : 0.88,
                    ),
                    track: Colors.white.withValues(alpha: 0.22),
                    thickness: _drag != null ? 12 : 7,
                    flat: Center(
                      child: AnimatedContainer(
                        duration: GlassTokens.fast,
                        curve: Curves.easeOutCubic,
                        height: _drag != null ? 12 : 7,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: x,
                            color: Colors.white.withValues(
                              alpha: _drag != null ? 1 : 0.88,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Row(
            children: [
              Text(UiUtils.clock(context, shown), style: timeStyle),
              const Spacer(),
              Text(UiUtils.clock(context, duration), style: timeStyle),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shuffle / previous / play-pause / next / repeat. Media controls keep
/// their left-to-right order in every language.
class _TransportRow extends ConsumerWidget {
  const _TransportRow({
    required this.onShuffle,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
    required this.onRepeat,
  });

  final VoidCallback onShuffle;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onRepeat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final (shuffle, repeat, playing, buffering) = ref.watch(
      playbackProvider.select(
        (s) => (s.isShuffle, s.repeatMode, s.isPlaying, s.isBuffering),
      ),
    );
    final Color dim = Colors.white.withValues(alpha: 0.95);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _ToggleIcon(
            key: const ValueKey('v2_shuffle'),
            icon: LucideIcons.shuffle,
            active: shuffle,
            tooltip: l10n.shuffleTitle,
            onTap: onShuffle,
          ),
          IconButton(
            key: const ValueKey('v2_previous'),
            tooltip: l10n.previousLabel,
            iconSize: 44,
            onPressed: onPrevious,
            icon: Icon(Icons.skip_previous_rounded, color: dim),
          ),
          Semantics(
            button: true,
            label: playing ? l10n.pause : l10n.play,
            child: GestureDetector(
              key: const ValueKey('v2_play_pause'),
              onTap: onPlayPause,
              child: SizedBox.square(
                dimension: 74,
                child: LiquidGlass(
                  borderRadius: BorderRadius.circular(37),
                  tint: kV2Green,
                  child: buffering && playing
                      ? const Padding(
                          padding: EdgeInsets.all(22),
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.black,
                          ),
                        )
                      : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.black,
                          size: 42,
                        ),
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('v2_next'),
            tooltip: l10n.nextLabel,
            iconSize: 44,
            onPressed: onNext,
            icon: Icon(Icons.skip_next_rounded, color: dim),
          ),
          _ToggleIcon(
            key: const ValueKey('v2_repeat'),
            icon: repeat == RepeatMode.one
                ? LucideIcons.repeat1
                : LucideIcons.repeat,
            active: repeat != RepeatMode.off,
            tooltip: l10n.repeatTooltip,
            onTap: onRepeat,
          ),
        ],
      ),
    );
  }
}

class _ToggleIcon extends StatelessWidget {
  const _ToggleIcon({
    super.key,
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: active,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: active ? kV2Green : Colors.white.withValues(alpha: 0.75),
            ),
            const SizedBox(height: 3),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: active ? kV2Green : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UtilityRow extends StatelessWidget {
  const _UtilityRow({
    required this.onLyrics,
    required this.onQueue,
    required this.onMore,
  });

  final VoidCallback onLyrics;
  final VoidCallback onQueue;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget button(Key key, IconData icon, String label, VoidCallback onTap) =>
        GlassButton(key: key, icon: icon, label: label, onPressed: onTap);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        button(
          const ValueKey('v2_lyrics'),
          LucideIcons.micVocal,
          l10n.lyrics,
          onLyrics,
        ),
        button(
          const ValueKey('v2_queue'),
          LucideIcons.listMusic,
          l10n.queue,
          onQueue,
        ),
      ],
    );
  }
}

// ---- Glass "more" sheet -----------------------------------------------------

Future<void> showV2MoreSheet({
  required BuildContext context,
  required Song song,
  required VoidCallback onShowLyrics,
  required VoidCallback onShowQueue,
  required VoidCallback onShowOptions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (sheetContext) => V2MoreSheet(
      song: song,
      onAction: (action) {
        Navigator.of(sheetContext).pop();
        switch (action) {
          case V2MoreAction.lyrics:
            onShowLyrics();
          case V2MoreAction.queue:
            onShowQueue();
          case V2MoreAction.options:
            onShowOptions();
          case V2MoreAction.sleepTimer:
            _showSleepTimer(context);
          case V2MoreAction.lyricsOffset:
            _showLyricsOffset(context, song);
          case V2MoreAction.share:
            break; // Handled inside the sheet.
          case V2MoreAction.equalizer:
            Navigator.of(
              context,
              rootNavigator: true,
            ).push(riseRoute<void>(const AndroidEqualizerScreen()));
          case V2MoreAction.quality:
            showQualityDetailsSheet(context, song, heroFromBadge: false);
          case V2MoreAction.startRadio:
            _startRadioFrom(context, song);
        }
      },
    ),
  );
}

void _showSleepTimer(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) {
        final playback = ref.read(playbackProvider.notifier);
        return SleepTimerSheet(
          isActive: ref.watch(
            playbackProvider.select((s) => s.isSleepTimerActive),
          ),
          onSelectDuration: (d) {
            playback.startSleepTimer(duration: d);
            Navigator.of(sheetContext).pop();
          },
          onSelectEndOfTrack: () {
            playback.startSleepTimer(songCount: 1);
            Navigator.of(sheetContext).pop();
          },
          onCancel: () {
            playback.stopSleepTimer();
            Navigator.of(sheetContext).pop();
          },
        );
      },
    ),
  );
}

void _showLyricsOffset(BuildContext context, Song song) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) => LyricsOffsetSheet(
        initialOffsetSeconds: (song.lyricsOffsetMs ?? 0) / 1000,
        onChanged: (seconds) => ref
            .read(playbackProvider.notifier)
            .updateSongLyricsOffset(song.id, (seconds * 1000).round()),
      ),
    ),
  );
}

/// A YouTube Music radio from the playing song (online songs by their
/// video id; library songs are matched by title and artist first).
void _startRadioFrom(BuildContext context, Song song) {
  final container = ProviderScope.containerOf(context, listen: false);
  final id = OnlineStreamHook.videoIdOf(song);
  final artists = song.artist == null || song.artist!.isEmpty
      ? const <ClientArtistRef>[]
      : [ClientArtistRef(song.artist!)];
  final seed = id != null
      ? ClientTrack(
          title: song.title,
          artists: artists,
          ytVideoId: id,
          source: ClientSource.ytm,
        )
      : unmatchedTrack(title: song.title, artist: song.artist ?? '');
  runClientPlay(
    context,
    song.title,
    () => container.read(clientPlaybackProvider).startRadio(seed),
  );
}

enum V2MoreAction {
  lyrics,
  queue,
  startRadio,
  equalizer,
  quality,
  sleepTimer,
  lyricsOffset,
  share,
  options,
}

/// Frosted sheet with the player's secondary actions. The blur is skipped
/// (solid fill instead) with Reduce effects on.
class V2MoreSheet extends ConsumerWidget {
  const V2MoreSheet({super.key, required this.song, required this.onAction});

  final Song song;
  final ValueChanged<V2MoreAction> onAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final reduce =
        ref.watch(
          novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
        ) ||
        !liveBlurAllowed(context, ref);
    final online = OnlineStreamHook.isOnline(song);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final art = song.artPath;
    final network = art != null && art.startsWith('http');

    final items = <(V2MoreAction, IconData, String)>[
      (V2MoreAction.queue, LucideIcons.listMusic, l10n.queue),
      (V2MoreAction.lyrics, LucideIcons.micVocal, l10n.lyrics),
      // YouTube Music radio is part of the Client (gated off for now).
      if (kClientEnabled)
        (V2MoreAction.startRadio, LucideIcons.radio, l10n.playerMenuStartRadio),
      (V2MoreAction.equalizer, LucideIcons.slidersVertical, l10n.equalizer),
      if (!online)
        (
          V2MoreAction.quality,
          LucideIcons.audioWaveform,
          l10n.playerMenuQuality,
        ),
      (V2MoreAction.sleepTimer, LucideIcons.timer, l10n.playerMenuSleepTimer),
      if (!online)
        (
          V2MoreAction.lyricsOffset,
          LucideIcons.clock3,
          l10n.playerMenuLyricsOffset,
        ),
      if (!online)
        (V2MoreAction.share, LucideIcons.share2, l10n.playerMenuShare),
      // The full song menu of the classic player (add to playlist, album,
      // artist, edit tags, delete…): library songs only.
      if (!online)
        (
          V2MoreAction.options,
          LucideIcons.ellipsis,
          l10n.playerMenuMoreOptions,
        ),
    ];

    final Widget content = Container(
      decoration: BoxDecoration(
        color: reduce
            ? const Color(0xFF1A1A1A)
            : const Color(0xFF1A1A1A).withValues(alpha: 0.72),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      // Transparent Material so the rows' ink shows on the frosted fill.
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const SizedBox(width: 8),
                    OptimizedImage(
                      imagePath: network ? null : art,
                      imageUrl: network ? art : null,
                      width: 52,
                      height: 52,
                      cacheWidth: (52 * dpr).round(),
                      cacheHeight: (52 * dpr).round(),
                      borderRadius: BorderRadius.circular(UiUtils.artCorner(8)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jostStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            song.artist ?? l10n.unknownArtist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jostStyle(
                              color: Colors.white60,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    WeeklyStarButton(track: v2StarTrackFor(song)),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                const SizedBox(height: 6),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (action, icon, label) in items)
                          ListTile(
                            key: ValueKey('v2_more_${action.name}'),
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            leading: Icon(icon, color: Colors.white, size: 21),
                            title: Text(
                              label,
                              style: AppFonts.jostStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            onTap: () {
                              AppHaptics.light();
                              if (action == V2MoreAction.share) {
                                ref
                                    .read(playbackProvider.notifier)
                                    .shareSong(song);
                              }
                              onAction(action);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: reduce
          ? content
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: content,
            ),
    );
  }
}
