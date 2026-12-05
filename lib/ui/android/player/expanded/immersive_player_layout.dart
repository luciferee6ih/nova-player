import 'package:nova_player/ui/android/player/expanded/pause_shrink.dart';
import 'package:nova_player/ui/widgets/player/seek_wave.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/ui/android/player/expanded/player_lyric_line.dart';
// NOVA 1.1 "Immersive" Now Playing (the fifth player style, default for new
// installs): the cover edge to edge over the top ~55 % of the screen,
// melting into a background made of its own colours (blurred once, cached
// per cover: BlurredBackgroundArt), the title and artist on the reading
// side with small round buttons (more, heart, quality) on the other, a thin
// seek bar with the times and the quality label, large previous / play /
// next glyphs without circles, a volume row, and queue / output / lyrics at
// the bottom.
//
// Cheap on slower phones by construction: no live blur, no ShaderMask and
// no per-frame saveLayer. The cover's matte fade (sharp cover over its own
// blurred copy, one smooth gradient) is baked once per cover into an image,
// the background is a cached pre-blurred image under a flat veil, and only
// the seek bar and the volume row rebuild while playing (each behind a
// RepaintBoundary).

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/core/providers/player_expand_provider.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/artwork_palette.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/playback/data/audio_analyzer.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/domain/quality_badge_style.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/shell/blurred_background_art.dart';
import 'package:nova_player/ui/android/shell/music_bar/fluid_player_motion.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';
import 'package:nova_player/ui/widgets/player/quality_badge.dart';

import 'android_expanded_player.dart' show currentSongAnalysisProvider;
import 'player_style_picker.dart';
import 'player_output_volume.dart';
import 'position_reporter.dart';
import 'quality_details_sheet.dart';

/// Share of the screen height the cover takes (its fade included).
const double kImmersiveArtShare = 0.56;

/// Where the cover's fade starts, as a share of the cover's height.
const double kImmersiveFadeFrom = 0.62;

/// The rect of the visible cover's square (cover-fitted into the top
/// region), for the Fluid Player's open/close morph.
Rect immersiveArtSquare(Size screen) {
  final double h = screen.height * kImmersiveArtShare;
  final double side = math.max(screen.width, h);
  return Rect.fromLTWH((screen.width - side) / 2, (h - side) / 2, side, side);
}

class ImmersivePlayerLayout extends ConsumerStatefulWidget {
  const ImmersivePlayerLayout({
    super.key,
    required this.song,
    required this.playerRootKey,
    required this.enableSlide,
    required this.fadeWithSlide,
    required this.onShowLyrics,
    required this.onShowQueue,
    required this.onShowOptions,
    this.glass = true,
    this.onCollapse,
  });

  final Song song;
  final GlobalKey playerRootKey;
  final bool enableSlide;
  final Widget Function(Widget child, FluidSectionMotion motion) fadeWithSlide;
  final VoidCallback onShowLyrics;
  final VoidCallback onShowQueue;
  final VoidCallback onShowOptions;

  /// Liquid Glass look: the round buttons are glass; off, plain
  /// translucent circles.
  final bool glass;
  final VoidCallback? onCollapse;

  @override
  ConsumerState<ImmersivePlayerLayout> createState() =>
      _ImmersivePlayerLayoutState();
}

class _ImmersivePlayerLayoutState extends ConsumerState<ImmersivePlayerLayout> {
  Playback get _playback => ref.read(playbackProvider.notifier);

  /// The last cover palette, kept while the next song's is read so the
  /// tint cross-fades instead of dropping to plain for a moment.
  ArtworkPalette? _lastPalette;

  void _afterThisFrame(VoidCallback action) {
    SchedulerBinding.instance.endOfFrame.then((_) {
      if (mounted) action();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final song = widget.song;
    final fade = widget.fadeWithSlide;
    final bool light = Theme.of(context).brightness == Brightness.light;
    final Color ink = light ? const Color(0xFF111113) : Colors.white;
    final Color inkMuted = light
        ? const Color(0xFF3C3C43)
        : Colors.white.withValues(alpha: 0.66);
    // Tint from the cover (read off the UI thread, cached per artwork).
    final String artPath = song.artPath ?? '';
    final ArtworkPalette? read = artPath.isEmpty
        ? null
        : ref.watch(artworkPaletteProvider(artPath)).value;
    if (read != null) _lastPalette = read;
    // Settings > Now Playing > "Tint from the cover" (Immersive).
    final bool tint = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.immersiveCoverTint),
    );
    final ArtworkPalette? palette = artPath.isEmpty || !tint
        ? null
        : _lastPalette;
    final bool lyricLine =
        ref.watch(
          novaFeatureSettingsProvider.select((s) => s.immersiveLyricLine),
        ) &&
        ref.watch(playerLyricLinesProvider.select((l) => l.isNotEmpty));
    final Color accent = palette?.accent(light) ?? ink;

    return LayoutBuilder(
      builder: (context, box) {
        final Size size = box.biggest;
        final EdgeInsets pad = MediaQuery.paddingOf(context);
        final double artH = size.height * kImmersiveArtShare;
        const double side = 24;
        return Stack(
          fit: StackFit.expand,
          children: [
            fade(
              _ImmersiveBackground(
                song: song,
                light: light,
                wash: palette?.wash(light),
              ),
              FluidSectionMotion.backgroundFill,
            ),
            // The cover, edge to edge, fading into the background.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: artH,
              child: PositionReporter(
                ancestorKey: widget.playerRootKey,
                onPositionChanged: (_) => ref
                    .read(playerArtworkRectProvider.notifier)
                    .set(immersiveArtSquare(size)),
                child: GestureDetector(
                  onTap: widget.onShowLyrics,
                  child: HoldForPlayerStyles(
                    onLongPress: widget.onShowOptions,
                    child: PauseShrink(
                      radius: 28,
                      child: RepaintBoundary(
                        child: _FadedCover(
                          key: ValueKey(('immersive_art', song.artPath)),
                          artPath: song.artPath,
                          tint: palette?.wash(light),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Grabber: shows the sheet can be pulled down; a tap closes it.
            Positioned(
              top: pad.top + 6,
              left: 0,
              right: 0,
              child: fade(
                Center(
                  child: Semantics(
                    button: true,
                    label: MaterialLocalizations.of(context).closeButtonTooltip,
                    child: GestureDetector(
                      key: const ValueKey('immersive_grabber'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        AppHaptics.light();
                        widget.onCollapse?.call();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        child: Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(3),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x40000000),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                FluidSectionMotion.topBar,
              ),
            ),
            // Everything below the cover.
            Positioned(
              left: side,
              right: side,
              top: artH - 34,
              bottom: pad.bottom + 8,
              child: Column(
                children: [
                  fade(
                    _TitleRow(
                      song: song,
                      ink: ink,
                      inkMuted: inkMuted,
                      glass: widget.glass,
                      onMore: widget.onShowOptions,
                    ),
                    FluidSectionMotion.songInfo,
                  ),
                  // The synced line being sung; only with synced lyrics.
                  if (lyricLine)
                    fade(
                      SizedBox(
                        key: const ValueKey('immersive_lyric_line'),
                        height: PlayerLyricLine.rowHeight,
                        child: PlayerLyricLine(
                          width: size.width - side * 2,
                          scale: 0.9,
                          // The cover's contrast-fitted accent for the sung
                          // part; light mode: page ink, not white.
                          ink: light ? ink : null,
                          accent: accent,
                          onTap: widget.onShowLyrics,
                        ),
                      ),
                      FluidSectionMotion.songInfo,
                    ),
                  const Spacer(),
                  fade(
                    RepaintBoundary(
                      child: _SeekBar(
                        ink: ink,
                        inkMuted: inkMuted,
                        accent: accent,
                      ),
                    ),
                    FluidSectionMotion.seekBar,
                  ),
                  const Spacer(),
                  fade(
                    _Transport(
                      ink: ink,
                      accent: accent,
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
                    ),
                    FluidSectionMotion.transportRow,
                  ),
                  const Spacer(),
                  fade(
                    RepaintBoundary(
                      child: MediaVolumeRow(
                        ink: ink,
                        inkMuted: inkMuted,
                        // Same direction as the seek bar above it.
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                    FluidSectionMotion.utilityRow,
                  ),
                  const SizedBox(height: 14),
                  fade(
                    _BottomRow(
                      ink: ink,
                      inkMuted: inkMuted,
                      light: light,
                      onQueue: widget.onShowQueue,
                      onLyrics: widget.onShowLyrics,
                      l10n: l10n,
                    ),
                    FluidSectionMotion.utilityRow,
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

/// The cover's own colours: blurred once per cover and cached, under a veil
/// (dark on the dark theme, light on the day theme). No cover: the accent
/// fading into the page.
class _ImmersiveBackground extends ConsumerWidget {
  const _ImmersiveBackground({
    required this.song,
    required this.light,
    this.wash,
  });

  final Song song;
  final bool light;

  /// The cover palette's tint, washed over the top and cross-faded
  /// between songs.
  final Color? wash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Color page = light ? const Color(0xFFF2F2F7) : Colors.black;
    final art = song.artPath;
    if (art == null || art.isEmpty) {
      final accent = ref.watch(settingsProvider.select((s) => s.accent));
      return DecoratedBox(
        key: const ValueKey('immersive_bg_plain'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(accent, page, 0.45)!, page],
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: Stack(
        key: const ValueKey('immersive_bg_art'),
        fit: StackFit.expand,
        children: [
          ColoredBox(color: page),
          BlurredBackgroundArt(
            song: song,
            sigma: 30,
            saturation: 1.25,
            placeholder: false,
          ),
          ColoredBox(
            color: light
                ? Colors.white.withValues(alpha: 0.55)
                : Colors.black.withValues(alpha: 0.42),
          ),
          _PaletteWash(color: wash),
        ],
      ),
    );
  }
}

/// The cover fitted to cover its box; its lower part melts into a soft,
/// blurred ("matte") version of itself, then into the page (1.1.1). The
/// look is baked once per cover and size into a single image (one smooth
/// alpha gradient on the sharp cover over its blurred self; see
/// [MatteCoverPainter]), so a frame of motion only draws that image: no live
/// blur, no saveLayer, no strips. A cheap gradient on top tints the melt
/// with the cover's palette.
class _FadedCover extends StatefulWidget {
  const _FadedCover({super.key, required this.artPath, this.tint});

  final String? artPath;

  /// The cover palette's wash (null: plain dark).
  final Color? tint;

  @override
  State<_FadedCover> createState() => _FadedCoverState();
}

class _FadedCoverState extends State<_FadedCover> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;

  /// The baked matte cover and what it was baked for.
  ui.Image? _baked;
  Object? _bakedFor;
  Object? _baking;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  void _resolve() {
    final path = widget.artPath;
    if (path == null || path.isEmpty) return;
    final mq = MediaQuery.of(context);
    // Decoded at the screen's width in pixels: the cover is never drawn
    // larger than the screen's height share, so this is sharp and small.
    final int px = (mq.size.width * mq.devicePixelRatio).round().clamp(
      200,
      1400,
    );
    final ImageStream stream = ResizeImage(
      artImage(path),
      width: px,
      policy: ResizeImagePolicy.fit,
    ).resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key) return;
    _stop();
    _listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      setState(() {
        _info?.dispose();
        _info = info;
      });
    }, onError: (_, _) {});
    _stream = stream..addListener(_listener!);
  }

  void _stop() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _stream = null;
    _listener = null;
  }

  void _bake(ui.Image src, Size size, double dpr, Object key) {
    if (_baking == key) return;
    _baking = key;
    final int w = (size.width * dpr).round();
    final int h = (size.height * dpr).round();
    if (w <= 0 || h <= 0) return;
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    c.scale(dpr);
    MatteCoverPainter.paintMatte(c, size, src);
    final ui.Picture pic = rec.endRecording();
    pic.toImage(w, h).then((img) {
      pic.dispose();
      if (!mounted || _baking != key) {
        img.dispose();
        return;
      }
      setState(() {
        _baked?.dispose();
        _baked = img;
        _bakedFor = key;
      });
    }, onError: (_) => pic.dispose());
  }

  @override
  void dispose() {
    _stop();
    _info?.dispose();
    _baked?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _info?.image;
    if (image == null) return const SizedBox.expand();
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final Size size = box.biggest;
        final Object key = (identityHashCode(image), size, dpr);
        final ui.Image? baked = _bakedFor == key ? _baked : null;
        if (baked == null) {
          // Until the bake lands (a frame or two after a new cover).
          SchedulerBinding.instance.addPostFrameCallback((_) {
            if (mounted) _bake(image, size, dpr, key);
          });
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            if (baked != null)
              RawImage(
                key: const ValueKey('immersive_cover_baked'),
                image: baked,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.low,
              )
            else
              CustomPaint(
                key: const ValueKey('immersive_cover_live'),
                size: Size.infinite,
                painter: MatteCoverPainter(image),
              ),
            // The palette's tint over the melt (one gradient, dithered by
            // the engine), darkening a little toward the title.
            IgnorePointer(
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: widget.tint ?? Colors.black),
                duration: kPaletteFade,
                builder: (context, c, _) {
                  final Color base = Color.lerp(
                    Colors.black,
                    c ?? Colors.black,
                    0.45,
                  )!;
                  return DecoratedBox(
                    key: const ValueKey('immersive_cover_tint'),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        // Peaks over the melt and is gone again at the
                        // box's bottom edge, so no line shows where the
                        // cover's box ends.
                        colors: [
                          base.withValues(alpha: 0),
                          base.withValues(alpha: 0),
                          base.withValues(alpha: 0.22),
                          base.withValues(alpha: 0.14),
                          base.withValues(alpha: 0),
                        ],
                        stops: const [0.0, kImmersiveFadeFrom, 0.8, 0.9, 1.0],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Paints [image] cover-fitted; from [kImmersiveFadeFrom] of the height down
/// the sharp cover gives way, along one smooth eased alpha gradient, to a
/// blurred copy of itself, which in turn fades out at the bottom into
/// whatever is behind. Baked once into an image by _FadedCover; painted live
/// only until that bake lands.
class MatteCoverPainter extends CustomPainter {
  MatteCoverPainter(this.image);

  final ui.Image image;

  /// Alpha stops of an eased (smoothstep) fall from 1 to 0, sampled finely
  /// enough that the linear pieces between them read as one curve.
  static List<double> easedStops(int n) => [
    for (int i = 0; i < n; i++) i / (n - 1),
  ];

  static ui.Gradient _fall(Offset from, Offset to) {
    const int n = 12;
    final stops = easedStops(n);
    return ui.Gradient.linear(from, to, [
      for (final t in stops)
        Color.fromRGBO(0, 0, 0, 1 - Curves.easeInOut.transform(t)),
    ], stops);
  }

  static void paintMatte(
    Canvas canvas,
    Size size,
    ui.Image image, {
    double blurSigma = 18,
  }) {
    if (size.isEmpty) return;
    final double iw = image.width.toDouble(), ih = image.height.toDouble();
    final double scale = math.max(size.width / iw, size.height / ih);
    final double sw = size.width / scale, sh = size.height / scale;
    final Rect src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
    final Rect dst = Offset.zero & size;
    final double fadeTop = size.height * kImmersiveFadeFrom;
    final double fadeH = size.height - fadeTop;

    canvas.saveLayer(dst, Paint());
    // 1. The blurred self under the lower part.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, fadeTop - 24, size.width, size.height));
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.low
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: blurSigma,
          sigmaY: blurSigma,
          tileMode: TileMode.clamp,
        ),
    );
    canvas.restore();
    // 2. The sharp cover, masked by one smooth gradient.
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawRect(
      Rect.fromLTRB(0, fadeTop, size.width, size.height),
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = _fall(Offset(0, fadeTop), Offset(0, fadeTop + fadeH * 0.78)),
    );
    canvas.restore();
    // 3. Everything melts into the page at the very bottom.
    canvas.drawRect(
      Rect.fromLTRB(0, fadeTop, size.width, size.height),
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = _fall(
          Offset(0, fadeTop + fadeH * 0.30),
          Offset(0, size.height),
        ),
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) => paintMatte(canvas, size, image);

  @override
  bool shouldRepaint(MatteCoverPainter old) => !identical(old.image, image);
}

class _TitleRow extends ConsumerWidget {
  const _TitleRow({
    required this.song,
    required this.ink,
    required this.inkMuted,
    required this.glass,
    required this.onMore,
  });

  final Song song;
  final Color ink;
  final Color inkMuted;
  final bool glass;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bool fav = ref.watch(
      playbackProvider.select((s) => s.currentSong?.isFavorite ?? false),
    );
    final artist = song.artist;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                song.title,
                key: const ValueKey('immersive_title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              if (artist != null && artist.isNotEmpty)
                Text(
                  artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: inkMuted,
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _RoundButton(
          key: const ValueKey('immersive_more'),
          glass: glass,
          ink: ink,
          icon: LucideIcons.ellipsis,
          label: l10n.playerMore,
          onTap: () {
            AppHaptics.light();
            onMore();
          },
        ),
        const SizedBox(width: 10),
        _RoundButton(
          key: const ValueKey('immersive_favorite'),
          glass: glass,
          ink: fav ? const Color(0xFFFF3B5C) : ink,
          icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          label: l10n.favorites,
          selected: fav,
          onTap: () {
            AppHaptics.light();
            ref.read(playbackProvider.notifier).toggleFavorite();
          },
        ),
        const SizedBox(width: 10),
        _RoundButton(
          key: const ValueKey('immersive_quality'),
          glass: glass,
          ink: ink,
          icon: LucideIcons.audioLines,
          label: l10n.playerMenuQuality,
          onTap: () {
            AppHaptics.light();
            showQualityDetailsSheet(context, song, heroFromBadge: false);
          },
        ),
      ],
    );
  }
}

/// A small round translucent button (glass with the glass look).
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.glass,
    required this.ink,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final bool glass;
  final Color ink;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  static const double size = 38;

  @override
  Widget build(BuildContext context) {
    final bool light = Theme.of(context).brightness == Brightness.light;
    final Widget face = glass
        ? LiquidGlass(
            borderRadius: BorderRadius.circular(size / 2),
            shadow: false,
            child: Center(child: Icon(icon, size: 19, color: ink)),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (light ? Colors.black : Colors.white).withValues(
                alpha: 0.12,
              ),
            ),
            child: Center(child: Icon(icon, size: 19, color: ink)),
          );
    return Tooltip(
      message: label,
      child: Semantics(
        selected: selected,
        child: GlassPressable(
          onTap: onTap,
          semanticLabel: label,
          borderRadius: BorderRadius.circular(size / 2),
          child: SizedBox.square(dimension: size, child: face),
        ),
      ),
    );
  }
}

/// Thin seek bar with the elapsed time, the quality label and the total.
/// The only part that rebuilds with the position (behind its own
/// RepaintBoundary); the times stay left-to-right in every language.
class _SeekBar extends ConsumerStatefulWidget {
  const _SeekBar({
    required this.ink,
    required this.inkMuted,
    required this.accent,
  });

  /// Fill colour: the cover palette's accent (cross-fades between songs).
  final Color accent;

  final Color ink;
  final Color inkMuted;

  @override
  ConsumerState<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<_SeekBar> {
  double? _drag;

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
    final int ms = duration.inMilliseconds;
    final double f =
        _drag ??
        (ms <= 0 ? 0.0 : (position.inMilliseconds / ms).clamp(0.0, 1.0));
    final Duration shown = _drag != null ? duration * _drag! : position;
    final timeStyle = TextStyle(
      fontSize: 12.5,
      color: widget.inkMuted,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            // Full width: a CustomPaint without a child takes no room of
            // its own, so without this the bar (and its touch area) was 0 px
            // wide.
            width: double.infinity,
            height: 24,
            child: LayoutBuilder(
              builder: (context, box) {
                double at(Offset p) => (p.dx / box.maxWidth).clamp(0.0, 1.0);
                return GestureDetector(
                  key: const ValueKey('immersive_seek_bar'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    AppHaptics.light();
                    ref
                        .read(playbackProvider.notifier)
                        .seek(duration * at(d.localPosition));
                  },
                  onHorizontalDragStart: (d) {
                    ref.read(playbackProvider.notifier).startScrubbing();
                    setState(() => _drag = at(d.localPosition));
                  },
                  onHorizontalDragUpdate: (d) =>
                      setState(() => _drag = at(d.localPosition)),
                  onHorizontalDragEnd: (_) => _end(),
                  onHorizontalDragCancel: _end,
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: widget.accent),
                    duration: kPaletteFade,
                    builder: (context, fill, _) => SeekWave(
                      fraction: f,
                      fill: (fill ?? widget.accent).withValues(
                        alpha: _drag != null ? 1 : 0.9,
                      ),
                      track: widget.ink.withValues(alpha: 0.22),
                      thickness: _drag != null ? 9 : 5,
                      flat: CustomPaint(
                        painter: _ThinBarPainter(
                          fraction: f,
                          active: _drag != null,
                          fill: fill ?? widget.accent,
                          track: widget.ink.withValues(alpha: 0.22),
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
              const _QualityLabel(),
              const Spacer(),
              Text(UiUtils.clock(context, duration), style: timeStyle),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThinBarPainter extends CustomPainter {
  _ThinBarPainter({
    required this.fraction,
    required this.active,
    required this.fill,
    required this.track,
  });

  final double fraction;
  final bool active;
  final Color fill;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final double h = active ? 9 : 5;
    final double top = (size.height - h) / 2;
    final RRect rr = RRect.fromLTRBR(
      0,
      top,
      size.width,
      top + h,
      Radius.circular(h / 2),
    );
    canvas.drawRRect(rr, Paint()..color = track);
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      Rect.fromLTWH(0, top, size.width * fraction, h),
      Paint()..color = fill.withValues(alpha: active ? 1 : 0.9),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThinBarPainter old) =>
      old.fraction != fraction ||
      old.active != active ||
      old.fill != fill ||
      old.track != track;
}

/// The quality label between the times ("FLAC 24/96", "MP3 320"), tinted
/// by the badge style; tap for the quality details.
class _QualityLabel extends ConsumerWidget {
  const _QualityLabel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song = ref.watch(playbackProvider.select((s) => s.currentSong));
    if (song == null) return const SizedBox.shrink();
    final String path = song.path;
    final cached = path.isNotEmpty
        ? AudioAnalyzer.getCachedAnalysis(path)
        : null;
    final QualityInfo info = cached != null
        ? QualityInfo.fromAnalysis(cached)
        : ref
                  .watch(currentSongAnalysisProvider)
                  .whenOrNull(
                    data: (a) => a == null ? null : QualityInfo.fromAnalysis(a),
                  ) ??
              (path.isNotEmpty
                  ? QualityInfo.fromPath(path)
                  : const QualityInfo(tier: QualityTier.high));
    final settings = ref.watch(settingsProvider);
    final style = QualityBadgeStyle.fromSettings(settings);
    final String text = QualityBadge.textFor(
      context,
      info,
      style,
      shortTier: true,
    );
    final bool light = Theme.of(context).brightness == Brightness.light;
    final Color base = light
        ? const Color(0xFF3C3C43)
        : Colors.white.withValues(alpha: 0.6);
    return GestureDetector(
      key: const ValueKey('immersive_quality_label'),
      onTap: () => showQualityDetailsSheet(context, song, heroFromBadge: false),
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: base,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// Previous / play-pause / next as large glyphs, no circles. Media controls
/// keep their left-to-right order in every language (as everywhere else in
/// NOVA and Android's media guidelines).
class _Transport extends ConsumerWidget {
  const _Transport({
    required this.ink,
    required this.accent,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
  });

  final Color ink;

  /// The play / pause glyph's colour (cover palette accent).
  final Color accent;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bool playing = ref.watch(playbackProvider.select((s) => s.isPlaying));
    Widget glyph(
      Key key,
      IconData icon,
      double size,
      String label,
      VoidCallback onTap, {
      bool tinted = false,
    }) => GlassPressable(
      key: key,
      onTap: onTap,
      semanticLabel: label,
      scale: 1.12,
      borderRadius: BorderRadius.circular(size),
      child: SizedBox(
        width: size + 28,
        height: size + 20,
        child: Center(
          child: tinted
              ? TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: accent),
                  duration: kPaletteFade,
                  builder: (context, c, _) =>
                      Icon(icon, size: size, color: c ?? accent),
                )
              : Icon(icon, size: size, color: ink),
        ),
      ),
    );
    // Follows the reading direction, as in the owner's reference: in RTL
    // next (pointing right) sits on the left and previous on the right.
    // The glyphs themselves never mirror.
    return Directionality(
      textDirection: Directionality.of(context),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          glyph(
            const ValueKey('immersive_previous'),
            Icons.fast_rewind_rounded,
            46,
            l10n.previousLabel,
            onPrevious,
          ),
          glyph(
            const ValueKey('immersive_play_pause'),
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            62,
            playing ? l10n.pause : l10n.play,
            onPlayPause,
            tinted: true,
          ),
          glyph(
            const ValueKey('immersive_next'),
            Icons.fast_forward_rounded,
            46,
            l10n.nextLabel,
            onNext,
          ),
        ],
      ),
    );
  }
}

/// Queue, output device and lyrics.
class _BottomRow extends StatelessWidget {
  const _BottomRow({
    required this.ink,
    required this.inkMuted,
    required this.light,
    required this.onQueue,
    required this.onLyrics,
    required this.l10n,
  });

  final Color ink;
  final Color inkMuted;
  final bool light;
  final VoidCallback onQueue;
  final VoidCallback onLyrics;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    Widget button(Key key, IconData icon, String label, VoidCallback onTap) =>
        Tooltip(
          message: label,
          child: GlassPressable(
            key: key,
            onTap: () {
              AppHaptics.light();
              onTap();
            },
            semanticLabel: label,
            child: SizedBox(
              width: 56,
              height: 44,
              child: Center(child: Icon(icon, size: 23, color: ink)),
            ),
          ),
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        button(
          const ValueKey('immersive_queue'),
          LucideIcons.listMusic,
          l10n.queue,
          onQueue,
        ),
        OutputDeviceButton(ink: ink, light: light),
        button(
          const ValueKey('immersive_lyrics'),
          LucideIcons.messageSquareQuote,
          l10n.lyrics,
          onLyrics,
        ),
      ],
    );
  }
}

/// How long the cover tint takes to cross-fade to the next song's.
const Duration kPaletteFade = Duration(milliseconds: 650);

/// The cover palette's colour washed over the top of the background,
/// fading out by the middle; cross-fades between songs. Nothing when the
/// palette isn't read yet (first song) or there is no cover.
class _PaletteWash extends StatelessWidget {
  const _PaletteWash({this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color ?? const Color(0x00000000)),
      duration: kPaletteFade,
      builder: (context, c, _) {
        final Color top = c ?? const Color(0x00000000);
        if (top.a == 0) return const SizedBox.shrink();
        return DecoratedBox(
          key: const ValueKey('immersive_palette_wash'),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                top.withValues(alpha: top.a * 0.75),
                top.withValues(alpha: top.a * 0.45),
                top.withValues(alpha: 0),
              ],
              stops: const [0, 0.55, 1],
            ),
          ),
        );
      },
    );
  }
}
