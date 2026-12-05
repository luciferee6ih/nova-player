# Changelog

All notable changes to NOVA Player.

## [1.1.2] - 2026-12

### New (all off by default, Settings > Appearance)
- Liquid glass lens: the tab bar, search and mini player bend what is behind them like a lens and take the cover's colour. Falls back to the normal glass on phones whose graphics engine cannot draw the lens, if the effect fails to load, and always with Reduce effects.
- Swipe the mini player left or right for the next or previous song (direction follows the language, right to left in Persian).
- Cover glow: a soft glow in the cover's colour under the mini player.
- Shrink cover on pause: in the player the cover settles slightly smaller while paused and springs back on play.

### Restored
- The wavy seek bar from 1.0 is back in every player style (Immersive, NOVA v2, Linear, Card, Arc, Classic), on by default, and Settings > Now playing > Progress bar style is listed for every style (it was only shown with Classic). Wave on/off, height, length, speed, from the start and keep while paused apply to all styles; thickness and thumb options apply to the Classic bar and the lyrics screen.

### Improved
- The mini player and the folded tab bar are one element: the bar folds and unfolds in one motion that starts from rest, with no jump at either end, and the player behind the mini bar is no longer rebuilt at each fold.
- Folding on scroll waits for a short, deliberate scroll (a flick decides at once) and ignores the bounce at the end of a list.
- Home rows, song rows, lyric lines and the mini player's entrance no longer rebuild themselves when their animation ends.

### Fixed
- Mini player showed an empty space when a song has no cover.
- After a swipe to skip, the song changes as soon as the bar leaves (it waited about a second).

### فارسی
**تازه (همه به‌طور پیش‌فرض خاموش، تنظیمات > ظاهر)**
- عدسی شیشهٔ مایع: نوار تب‌ها، جست‌وجو و پخش‌کنندهٔ کوچک مثل عدسی پشتِ خود را خم می‌کنند و رنگ کاور را می‌گیرند. روی گوشی‌هایی که موتور گرافیکی‌شان عدسی را نمی‌کشد، اگر جلوه بارگیری نشود، و همیشه با «کاهش جلوه‌ها»، شیشهٔ معمولی نشان داده می‌شود.
- کشیدن پخش‌کنندهٔ کوچک به چپ و راست برای آهنگ بعدی یا قبلی (جهت با زبان برنامه هماهنگ است).
- درخشش کاور: درخششی نرم به رنگ کاور زیر پخش‌کنندهٔ کوچک.
- کوچک شدن کاور هنگام توقف: در پخش‌کننده کاور هنگام توقف کمی کوچک‌تر می‌شود و با پخش برمی‌گردد.

**بازگردانده شد**
- نوار پیشرفت موج‌دارِ نسخهٔ ۱.۰ در همهٔ سبک‌های پخش‌کننده (فراگیر، NOVA v2، خطی، کارت، کمان، کلاسیک) برگشت و به‌طور پیش‌فرض روشن است؛ «تنظیمات > در حال پخش > سبک نوار پیشرفت» برای همهٔ سبک‌ها نمایش داده می‌شود (قبلاً فقط با کلاسیک). روشن/خاموش موج، ارتفاع، طول، سرعت، از ابتدا و حفظ هنگام توقف روی همهٔ سبک‌ها اعمال می‌شود؛ ضخامت و دستگیره برای نوار کلاسیک و صفحهٔ متن آهنگ است.

**بهبود**
- پخش‌کنندهٔ کوچک و نوار تبِ جمع‌شده یک عنصرند: جمع و باز شدن نوار یک حرکت است که از حالت سکون شروع می‌شود، بدون پرش در ابتدا و انتها، و پخش‌کنندهٔ پشت نوار در هر بار جمع شدن از نو ساخته نمی‌شود.
- جمع شدن نوار هنگام اسکرول منتظر یک اسکرول کوتاه و عمدی می‌ماند (کشیدن سریع فوراً تصمیم می‌گیرد) و برگشتِ انتهای فهرست را نادیده می‌گیرد.
- ردیف‌های خانه، ردیف آهنگ‌ها، خطوط متن آهنگ و ورود پخش‌کنندهٔ کوچک دیگر در پایان انیمیشن از نو ساخته نمی‌شوند.

**رفع اشکال**
- پخش‌کنندهٔ کوچک برای آهنگ بدون کاور جای خالی نشان می‌داد.
- پس از کشیدن برای رد کردن، آهنگ همان لحظه‌ای که نوار کنار می‌رود عوض می‌شود (حدود یک ثانیه منتظر می‌ماند).

## [1.1.1] - 2026-12

### Changed
- Light mode is off for now: the app is dark everywhere, the Theme option is hidden and a saved Light or System choice is ignored (it comes back once it is finished).

### Improved
- Tab bar: folding into three pieces while scrolling down (current tab, mini player, search) and opening back on the way up is one smooth animation, started by the scroll direction with a small threshold instead of following every pixel; the mini player shrinks onto its place in the folded bar and grows back out of it. No overshoot past the bar's full size.
- Immersive player: the cover melts softly into a blurred, cover-tinted version of itself instead of a striped fade; the effect is made once per cover, so it costs nothing while the player moves.
- Shared motion timing across the app (sheets, page transitions, the bar fold, chips), shorter on slower phones and with Reduce effects, instant with system animations off.
- Lyrics: no full-screen fade mask on slower phones.

### Fixed
- After dragging the player down to close it, the mini player (or the docked mini player in the folded bar) is there at once; it used to vanish for a second or more.
- Volume in the player is the phone's media volume: it shows its level with a fill and a thumb, follows the volume keys live, sets the volume while dragging, mute / full volume buttons, right to left in Persian.
- Output device button shows where music is playing now and updates as soon as it changes: phone speaker, wired or USB-C headphones, Bluetooth headphones (with their name), Bluetooth speaker, car, HDMI or cast.
- The signal path card opens and closes with a motion instead of popping in and out.
- The mini player rises in when it first appears instead of popping in.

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
