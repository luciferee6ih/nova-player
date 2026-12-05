part of 'premium_music_bar.dart';

/// Which part of the mini bar row a layer shows (1.1.2 docking: the info
/// and the play button ride the docking panel's two ends). Every layer
/// lays out the whole row, so the parts line up exactly at rest.
enum _MiniPart { all, info, play }

/// Width of the play button's section of the mini bar row ([width] wide):
/// flex 2 of 10 after the 6 px gap.
double miniPlayWidth(double width) => (width - 6.0) * 0.2;

/// Clips the info layer where the play button begins (paint time only).
class _InfoClip extends CustomClipper<Rect> {
  const _InfoClip(this.right);

  final double right;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, 0, right, size.height);

  @override
  bool shouldReclip(_InfoClip old) => old.right != right;
}

extension _MiniPlayerContent on PremiumMusicBarState {
  Widget _buildMiniPlayerContent(
    Song song,
    bool isPlaying,
    bool useBlur,
    Color? cardBgColor,
    double cardBlurAmount,
    dynamic settings, {
    bool compact = false,
    _MiniPart part = _MiniPart.all,
  }) {
    // A part this layer doesn't show: laid out (so the row lines up), not
    // painted, not hit, its tickers off.
    // The part a layer shows takes its taps over its whole section.
    Widget hidden(bool hide, Widget child) => !hide
        ? (part == _MiniPart.all
              ? child
              : ColoredBox(color: Colors.transparent, child: child))
        : TickerMode(
            enabled: false,
            child: IgnorePointer(child: Opacity(opacity: 0, child: child)),
          );
    Widget buildHero({required String tag, required Widget child}) {
      if (settings.enableSlideGesture) return child;
      return Hero(tag: tag, child: child);
    }

    final double artSize = compact ? 40.0 : 50.0;
    final double artRadius = compact ? 26.0 : 32.0;
    final double titleFontSize = compact ? 16.0 : 18.0;
    final double artistFontSize = compact ? 12.0 : 14.0;

    // The bar keeps one physical layout in every locale (art on the left,
    // play/pause on the right): the fluid morph art and the tap zones in
    // premium_music_bar.dart are placed in physical coordinates, so a
    // mirrored RTL row put the flying art on top of the play button.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: settings.enableSlideGesture ? 1.2 : 0.0,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left Section: Song Info
            Expanded(
              flex: 8,
              child: hidden(
                part == _MiniPart.play,
                PremiumSection(
                  useBlur: useBlur,
                  forceTransparent: settings.enableSlideGesture,
                  keepSurfaceOnDisableBlur: true,
                  backgroundColor: cardBgColor,
                  blurAmount: cardBlurAmount,
                  useExpanded: false,
                  onTap: null, // Handled by parent GestureDetector
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(36),
                    bottomLeft: Radius.circular(36),
                    topRight: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0),
                        child: SizedBox(
                          width: artSize,
                          height: artSize,
                          child: !settings.enableSlideGesture
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    artRadius,
                                  ),
                                  child: Hero(
                                    tag: 'album_art',
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        // Mini player shows static art only (Doc 20 §2 bug A17)
                                        OptimizedImage(
                                          imagePath:
                                              song.artPath != null &&
                                                  !song.artPath!.startsWith(
                                                    'http',
                                                  )
                                              ? song.artPath
                                              : null,
                                          imageUrl:
                                              song.artPath != null &&
                                                  song.artPath!.startsWith(
                                                    'http',
                                                  )
                                              ? song.artPath
                                              : null,
                                          fit: BoxFit.cover,
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : song.artPath == null
                              // No cover: the fluid bar's flying art is the
                              // cover, so without one the slot was blank.
                              ? DecoratedBox(
                                  key: const ValueKey('mini_art_placeholder'),
                                  decoration: BoxDecoration(
                                    color: NovaInk.fg.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(
                                      artRadius,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.music_note_rounded,
                                    size: artSize * 0.5,
                                    color: NovaInk.fg.withValues(alpha: 0.55),
                                  ),
                                )
                              : const SizedBox(),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            buildHero(
                              tag: 'song_title',
                              child: ScrollingText(
                                text: song.title,
                                style: AppFonts.jostStyle(
                                  color: NovaInk.fg,
                                  fontWeight: FontWeight.bold,
                                  fontSize: titleFontSize.ts,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            buildHero(
                              tag: 'song_artist',
                              child: ScrollingText(
                                text: artistAlbumLabel(
                                  song,
                                  context.l10n,
                                  showAlbum:
                                      settings.showAlbumNextToArtist as bool,
                                ),
                                style: AppFonts.jostStyle(
                                  color: NovaInk.fg.withValues(alpha: 0.5),
                                  fontSize: artistFontSize.ts,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            // Right Section: Play/Pause Button
            Expanded(
              flex: 2,
              child: hidden(
                part == _MiniPart.info,
                PremiumSection(
                  useBlur: useBlur,
                  forceTransparent: settings.enableSlideGesture,
                  keepSurfaceOnDisableBlur: true,
                  backgroundColor: cardBgColor,
                  blurAmount: cardBlurAmount,
                  heroTag: settings.enableSlideGesture
                      ? null
                      : 'player_play_pause_btn',
                  useExpanded: false,
                  onTap: null, // Handled by parent GestureDetector
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                    topRight: Radius.circular(36),
                    bottomRight: Radius.circular(36),
                  ),
                  child: Consumer(
                    builder: (context, ref, _) {
                      final isBuffering = ref.watch(
                        playbackProvider.select((s) => s.isBuffering),
                      );
                      return Center(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 2.0),
                              child: AnimatedPlayPauseIcon(
                                key: const ValueKey('mini_play_pause'),
                                isPlaying: isPlaying,
                                // The cover's accent with the app-wide tint on.
                                color: CoverTint.accentOf(context, NovaInk.fg),
                                size:
                                    (compact
                                            ? AppIcons.expandedPlayerPlayPauseIcon *
                                                  0.8
                                            : AppIcons
                                                  .expandedPlayerPlayPauseIcon)
                                        .s,
                              ),
                            ),
                            if (isBuffering)
                              SizedBox(
                                width: (compact ? 24.0 : 30.0).s,
                                height: (compact ? 24.0 : 30.0).s,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.0,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Theme.of(context).colorScheme.primary,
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
          ],
        ),
      ),
    );
  }
}
