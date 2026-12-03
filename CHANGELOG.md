# Changelog

All notable changes to NOVA Player.

## [1.1.0] - 2026-12

### New
- Immersive Now Playing style, the default for new installs: the cover edge to edge, title and buttons below it, a thin seek bar, large transport glyphs, volume, and queue / output device / lyrics at the bottom. In landscape it shows the Linear layout.
- The player is tinted by the song's cover again: background wash, seek bar and play button take the cover's colours and cross-fade between songs (colours are read off the UI thread and cached per cover).
- Light theme: Settings > Appearance > Theme (System, Light, Dark; System by default).
- Output device button opens Android's media output picker (falls back to Bluetooth settings).
- Hidden Developer section in About (tap the version 7 times): performance overlay and the device class.

### Improved
- Faster on slower phones (Redmi 12 class): no live blur, cached blurred covers, fewer rebuilds while playing. See docs/PERFORMANCE.md.
- Liquid glass: quicker shader path, dome and rim; buttons swell and lean with the finger.
- The bar stretches with fast swipes and collapses while scrolling, with a docked mini player.

### Fixed
- Dragging the open player down moves the whole sheet as one piece.

## [1.0.0-beta] - 2026-11

First beta of NOVA Player.

### Highlights
- Offline-first music player for Android, Linux and Windows (application id `com.theluciferee.novaplayer`).
- NOVA logo: launcher, adaptive/monochrome, notification, Linux and Windows icons.
- Line- and word-synced lyrics with a lyrics editor; 18-band equalizer, AutoEQ, ReplayGain, crossfade and gapless playback.
- In-app updates from the NOVA Player GitHub releases; beta builds are offered newer betas and the final release.
- Interface in 15 languages, including Persian (فارسی) with right-to-left layout.
- Crash reporting is off by default.
