# NOVA Player performance notes (1.1.0)

## Renderer

NOVA does **not** force Impeller on or off. There is no
`io.flutter.embedding.android.EnableImpeller` entry in the Android manifest
and no `--enable-impeller` / `--no-enable-impeller` flag in the build, so the
app runs with whatever Flutter 3.47 uses by default on each device (Impeller
on Vulkan where available, its OpenGL ES backend elsewhere). Shaders
(`shaders/liquid_glass.frag`) are compiled ahead of time by the Flutter tool,
so there is no first-use shader-compilation jank.

## Device class

`DevicePerformance` (lib/core/services/device_performance.dart) decides once
at startup whether the phone gets full or lighter effects:

- chip name (SoC model / hardware / board) matched against slower families
  (Helio, Dimensity 700-810, Snapdragon 4xx/6xx, Unisoc, Exynos 850/9611);
- Android's low-RAM flag and total memory (< 5 GB counts as slow);
- maximum CPU clock (< 2.4 GHz counts as slow);
- unknown numbers count as slow ("if unsure, slow").

`JankWatch` keeps watching frame times after startup and can still mark the
phone slow when more than 25 % of a 90-frame window runs over 1.5x the frame
budget. The verdict and its reason are shown in About > Developer (tap the
version 7 times).

## What slower phones skip

- **Live blur.** Glass on Auto draws solid glass (no `BackdropFilter`, no lens
  shader). `liveBlurAllowedProvider` gates every live blur: sheets, song
  info, quality card, search bar, sections, collection header, Home header
  bands, music bar frost, the floating bars.
- **Blurred images** are pre-blurred once and cached per cover
  (`BlurredBackgroundArt`) instead of `ImageFiltered` every frame.
- **ShaderMask / saveLayer fades** become plain gradients or painted strips
  (Home hero fade, the Immersive player's cover fade).
- Lyric-line blur, artwork swipe blur and the player art cross-fade are off.

## Everywhere

- Playback ticks rebuild only the seek bar and the time labels (each behind a
  `RepaintBoundary`); the player body watches narrow `select`s.
- Drags (open/close the player, sheet drag-to-dismiss) move one translated
  layer and update `ValueNotifier`s, not the whole player `build()`.
- The app theme never animates (`themeAnimationDuration: Duration.zero`); a
  new accent lands in one rebuild after the song-change motion.
- The cover palette (`ArtworkColors`, `ArtworkPalette`) is quantised on a
  background isolate from a 112 px copy and cached per artwork (48 entries),
  so tinting the player costs no UI frames; the tint cross-fades with cheap
  colour tweens.
- Springs settle quickly (selection lens damping 28).

## Checking on a device

About > Developer > Performance overlay shows Flutter's raster and UI
frame graphs on top of the app (debug aid; off by default).
