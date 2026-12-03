// Real-app previews of the v2 UI (Persian, dark theme, phone size 1080x2400)
// rendered from the actual widgets with fake data: Home with the pill bar,
// the Client tab, Top of the week, the v2 player (and its more sheet) and
// Settings > Appearance.
//
// NOVA_SHOT_DIR=/path flutter test test/widgets/v2_screenshot_test.dart
// writes the PNGs; without it only the layout checks run. Optional cover
// art is read from /tmp/v2art/cover1..6.png when present.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';
import 'package:nova_player/features/client/config/client_gate.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/playback/client_playback.dart';
import 'package:nova_player/features/client/presentation/client_home_tab.dart';
import 'package:nova_player/features/client/providers/client_providers.dart';
import 'package:nova_player/features/client/providers/spotify_connect_providers.dart';
import 'package:nova_player/features/client/trending/trending_providers.dart';
import 'package:nova_player/features/client/trending/trending_repository.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/library/presentation/providers/library/library_notifier.dart';
import 'package:nova_player/features/playback/data/crossmix/crossmix_settings.dart';
import 'package:nova_player/features/playback/domain/crossmix_models.dart';
import 'package:nova_player/features/playlists/presentation/screens/playlist_view.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/features/settings/domain/app_defaults.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/features/settings/presentation/screens/settings_category_screen.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/player/expanded/v2_player_layout.dart';
import 'package:nova_player/ui/android/shell/pill_navbar.dart';
import 'package:nova_player/ui/android/tabs/home/android_home_tab.dart';

const _shotDirEnv = 'NOVA_SHOT_DIR';

const _persianFonts = [
  '/tmp/Vazirmatn-Regular.ttf',
  '/tmp/Vazirmatn-Medium.ttf',
  '/tmp/Vazirmatn-SemiBold.ttf',
  '/tmp/Vazirmatn-Bold.ttf',
];

Future<void> _loadFamily(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File(f).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

List<String> _dir(String path) =>
    (Directory(path)
            .listSync()
            .whereType<File>()
            .map((f) => f.path)
            .where((p) => p.endsWith('.ttf') || p.endsWith('.otf')))
        .toList()
      ..sort();

Future<bool> _loadFonts() async {
  await _loadFamily('DM Sans', _dir('assets/fonts/dm_sans'));
  await _loadFamily('Poppins', _dir('assets/fonts/poppins'));
  await _loadFamily('Google Sans', _dir('assets/fonts/google_sans'));
  await _loadFamily('Jost', _dir('assets/fonts/jost'));
  await _loadFamily('Stack Sans Text', _dir('assets/fonts/stack_sans_text'));
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    await _loadFamily('MaterialIcons', [
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  }
  final lucide = await rootBundle.load(
    'packages/lucide_icons_flutter/assets/lucide.ttf',
  );
  await (FontLoader(
    'packages/lucide_icons_flutter/Lucide',
  )..addFont(Future.value(lucide))).load();

  final persian = _persianFonts.where((p) => File(p).existsSync());
  if (persian.isEmpty) return false;
  await _loadFamily('Vazirmatn', persian.toList());
  AppFonts.platformScriptFallback = const ['Vazirmatn'];
  return true;
}

ThemeData _appTheme() {
  const settingsAccent = Color(AppDefaults.accentColor);
  final colorScheme = ColorScheme.fromSeed(
    seedColor: settingsAccent,
    primary: settingsAccent,
    surface: Colors.black,
    surfaceContainer: const Color(0xFF0A0A0A),
    brightness: Brightness.dark,
  );
  const fontFamily = 'Stack Sans Text';
  final fallback = AppFonts.scriptFallbackFor(fontFamily);
  final textTheme = AppFonts.adjustTextTheme(
    ThemeData.dark().textTheme.apply(
      fontFamily: fontFamily,
      fontFamilyFallback: fallback,
      displayColor: Colors.white,
      bodyColor: Colors.white70,
    ),
    0,
    letterSpacingPercent: AppDefaults.letterSpacingPercent,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    fontFamily: fontFamily,
    fontFamilyFallback: fallback,
    textTheme: textTheme,
  );
}

// ---- Fake data ---------------------------------------------------------------

String? _art(int i) {
  final p = '/tmp/v2art/cover$i.png';
  return File(p).existsSync() ? p : null;
}

Song _song(int id, String title, String artist, int art, {int ms = 225000}) =>
    Song()
      ..id = id
      ..path = '/storage/emulated/0/Music/$id.mp3'
      ..title = title
      ..artist = artist
      ..album = artist
      ..artPath = _art(art)
      ..duration = ms
      ..playCount = 40 - id
      ..dateAdded = DateTime.utc(2026, 11, 1).add(Duration(days: id));

final List<Song> _songs = [
  _song(1, 'ستاره‌ها', 'همایون شجریان', 1),
  _song(2, 'Blinding Lights', 'The Weeknd', 2),
  _song(3, 'دلتنگی', 'شادمهر عقیلی', 3),
  _song(4, 'Levitating', 'Dua Lipa', 4),
  _song(5, 'بارون', 'محسن چاوشی', 5),
  _song(6, 'As It Was', 'Harry Styles', 6),
  _song(7, 'کجایی', 'رضا بهرام', 1),
  _song(8, 'Flowers', 'Miley Cyrus', 2),
];

class _FakeSettings extends Settings {
  @override
  AppSettings build() => AppSettings();
}

class _FakeFeatures extends NovaFeatureSettingsNotifier {
  _FakeFeatures(this.initial);
  final NovaFeatureSettings initial;
  @override
  NovaFeatureSettings build() => initial;
}

class _FakeCrossmix extends CrossmixSettingsNotifier {
  @override
  CrossmixSettings build() => const CrossmixSettings();
}

class _FakePlayback extends Playback {
  _FakePlayback(this.initial);
  final PlaybackState initial;
  @override
  PlaybackState build() => initial;
}

class _FakeLibrary extends Library {
  @override
  LibraryState build() => LibraryState(
    isInitialized: true,
    previewReady: true,
    songs: _songs,
    totalSongCount: _songs.length,
  );
}

class _FakeConnect extends SpotifyConnectNotifier {
  @override
  SpotifyConnectState build() => const SpotifyConnectState();
}

class _FakeFeed extends FeedNotifier {
  @override
  Future<List<ClientSection>> build() async => [
    ClientSection(
      title: 'Quick picks',
      items: [
        for (final (i, t) in const [
          ('Die With A Smile', 'Lady Gaga, Bruno Mars'),
          ('APT.', 'ROSÉ, Bruno Mars'),
          ('Espresso', 'Sabrina Carpenter'),
          ('عشق یعنی', 'سیروان خسروی'),
        ].indexed)
          ClientTrack(
            title: t.$1,
            artists: [ClientArtistRef(t.$2)],
            ytVideoId: 'feedVideo0$i',
            source: ClientSource.ytm,
          ),
      ],
    ),
  ];
}

final String _lc1 = localTrackId(title: 'ستاره‌ها', artist: 'همایون شجریان');
final String _lc3 = localTrackId(title: 'دلتنگی', artist: 'شادمهر عقیلی');

List<Map<String, Object>> _topItems() => [
  {
    'rank': 1,
    'trackId': _lc1,
    'title': 'ستاره‌ها',
    'artist': 'همایون شجریان',
    'stars': 128,
  },
  {
    'rank': 2,
    'trackId': 'yt:4NRXx6U8ABQ',
    'title': 'Blinding Lights',
    'artist': 'The Weeknd',
    'stars': 97,
  },
  {
    'rank': 3,
    'trackId': _lc3,
    'title': 'دلتنگی',
    'artist': 'شادمهر عقیلی',
    'stars': 81,
  },
  {
    'rank': 4,
    'trackId': 'yt:H5v3kku4y6Q',
    'title': 'As It Was',
    'artist': 'Harry Styles',
    'stars': 64,
  },
  {
    'rank': 5,
    'trackId': 'yt:kTJczUoc26U',
    'title': 'بی تو',
    'artist': 'ابی',
    'stars': 52,
  },
  {
    'rank': 6,
    'trackId': 'yt:TUVcZfQe-Kw',
    'title': 'Levitating',
    'artist': 'Dua Lipa',
    'stars': 40,
  },
  {
    'rank': 7,
    'trackId': 'yt:G7KNmW9a75Y',
    'title': 'Flowers',
    'artist': 'Miley Cyrus',
    'stars': 33,
  },
];

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

StarsRepository _starsRepo() => StarsRepository(
  baseUrl: 'https://nova.test',
  appKey: 'k',
  deviceId: () async => '3f2b8c1e-9a4d-4c7e-8b1a-0d2e3f4a5b6c',
  httpClient: MockClient((req) async {
    if (req.url.path == '/v1/top-week') {
      final items = _topItems();
      return _json({
        'schemaVersion': 1,
        'week': '2026-11-28',
        'weekStart': '2026-11-27T20:30:00.000Z',
        'weekEnd': '2026-12-04T20:30:00.000Z',
        'count': items.length,
        'items': items,
      });
    }
    return _json({
      'starred': {_lc1: true, 'yt:4NRXx6U8ABQ': true},
    });
  }),
);

TrendingRepository _trendingRepo() => TrendingRepository(
  baseUrl: 'https://nova.test',
  appKey: 'k',
  httpClient: MockClient(
    (req) async => _json({
      'schemaVersion': 1,
      'region': req.url.queryParameters['region'],
      'generatedAt': '2026-11-29T18:00:00Z',
      'items': [
        for (final (i, t) in const [
          ('میکس بیسدار سیستمی', 'DJ Sina'),
          ('خاطره', 'علی یاسینی'),
          ('دیوونه', 'مهراد هیدن'),
          ('شب‌های تهران', 'ماکان بند'),
        ].indexed)
          {
            'rank': i + 1,
            'title': t.$1,
            'artist': t.$2,
            'source': 'telegram:parsmusic',
          },
      ],
    }),
  ),
);

/// The song online Client rows play: tagged with its YouTube id.
Song _onlineSong() {
  final s = _song(90, 'Blinding Lights', 'The Weeknd', 2, ms: 200000)
    ..path = 'https://rr1.googlevideo.test/videoplayback?expire=1';
  OnlineStreamHook.mark(s, '4NRXx6U8ABQ');
  return s;
}

List<Override> _overrides({
  PlaybackState? playback,
  NovaFeatureSettings features = const NovaFeatureSettings(),
}) => [
  settingsProvider.overrideWith(_FakeSettings.new),
  novaFeatureSettingsProvider.overrideWith(() => _FakeFeatures(features)),
  crossmixSettingsProvider.overrideWith(_FakeCrossmix.new),
  playbackProvider.overrideWith(
    () => _FakePlayback(playback ?? PlaybackState()),
  ),
  libraryProvider.overrideWith(_FakeLibrary.new),
  dashboardRecentlyPlayedProvider.overrideWith(
    (ref) => Stream.value(_songs.take(5).toList()),
  ),
  dashboardPlaylistsProvider.overrideWith((ref) => Stream.value(const [])),
  starsRepositoryProvider.overrideWithValue(_starsRepo()),
  trendingRepositoryProvider.overrideWithValue(_trendingRepo()),
  feedProvider.overrideWith(_FakeFeed.new),
  clientOfflineProvider.overrideWithValue(false),
  spotifyConnectProvider.overrideWith(_FakeConnect.new),
  localStarIndexProvider.overrideWith(
    (ref) async => {_lc1: _songs[0].path, _lc3: _songs[2].path},
  ),
];

/// A root tab over the app background with the pill bar at the bottom,
/// laid out the way AndroidMainScreen stacks them.
Widget _withPillBar(Widget tab, int index) => Scaffold(
  backgroundColor: Colors.black,
  body: Stack(
    children: [
      Positioned.fill(child: tab),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: IgnorePointer(
          child: Container(
            height: 120,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.18),
                  Colors.black.withValues(alpha: 0.45),
                ],
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: PillNavbar(
          currentIndex: index,
          onTap: (_) {},
          onSearch: () {},
          // As the app shell passes it: the gated Client left out.
          order: visibleOfflineTabs(kDefaultOfflineTabOrder),
        ),
      ),
    ],
  ),
);

Future<void> _pumpApp(
  WidgetTester tester,
  Widget screen,
  GlobalKey boundary, {
  List<Override>? overrides,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides ?? _overrides(),
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _appTheme(),
          locale: const Locale('fa'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// Lets async providers, mock HTTP, file images and SVGs finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _save(WidgetTester tester, GlobalKey boundary, String file) async {
  expect(tester.takeException(), isNull);
  final dir = Platform.environment[_shotDirEnv];
  if (dir == null) return;
  await tester.runAsync(() async {
    final ro =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await ro.toImage(pixelRatio: 2.75);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$dir/$file')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  late bool hasPersianFont;

  setUpAll(() async {
    hasPersianFont = await _loadFonts();
    UiUtils.debugIsDesktopOverride = false;
  });

  tearDownAll(() => UiUtils.debugIsDesktopOverride = null);

  // 1080x2400 at 2.75 = 392.7 x 872.7 logical, status bar and gesture bar.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.view.padding = const FakeViewPadding(top: 66, bottom: 44);
    addTearDown(tester.view.reset);
  }

  testWidgets('Home with the v2 pill bar: no Client tab or card (gated)', (
    tester,
  ) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(tester, _withPillBar(const AndroidHomeTab(), 0), boundary);
    // kClientEnabled is false in 1.1.0: neither the tab nor the card.
    expect(find.text('کلاینت'), findsNothing);
    expect(find.text('کلاینت NOVA'), findsNothing);
    expect(find.textContaining('Client'), findsNothing);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'v2_home_fa.png');
  });

  testWidgets('Client tab: source switch, moods, Top of the week, trending', (
    tester,
  ) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      _withPillBar(const ClientHomeTab(), 3),
      boundary,
      overrides: _overrides(
        playback: PlaybackState(currentSong: _onlineSong()),
      ),
    );
    expect(find.text('یوتیوب موزیک'), findsOneWidget);
    // Quick picks lead the page; the mood chips start with "All".
    expect(find.text('انتخاب‌های سریع'), findsOneWidget);
    expect(find.text('همه'), findsWidgets);
    expect(find.text('آرامش'), findsOneWidget);
    await _save(tester, boundary, 'v2_client_fa.png');

    // Scrolled to the trending list.
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -520),
    );
    await _settle(tester);
    expect(find.text('ترندهای امروز'), findsOneWidget);
    await _save(tester, boundary, 'v2_client_trending_fa.png');

    // Spotify half, signed out: the connect card.
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, 900),
    );
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('client_source_1')));
    await _settle(tester);
    expect(
      find.byKey(const ValueKey('client_spotify_connect')),
      findsOneWidget,
    );
    await _save(tester, boundary, 'v2_client_spotify_fa.png');
  });

  testWidgets('Top of the week page', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(tester, const TopWeekScreen(), boundary);
    expect(find.text('Blinding Lights'), findsOneWidget);
    await _save(tester, boundary, 'v2_top_week_fa.png');
  });

  testWidgets('v2 player and its glass more sheet', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    final rootKey = GlobalKey();
    final song = _songs[0]..isFavorite = true;
    final calls = <String>[];
    await _pumpApp(
      tester,
      Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(
          key: rootKey,
          child: V2PlayerLayout(
            song: song,
            playerRootKey: rootKey,
            enableSlide: false,
            fadeWithSlide: (child, _) => child,
            onCollapse: () => calls.add('collapse'),
            onShowLyrics: () => calls.add('lyrics'),
            onShowQueue: () => calls.add('queue'),
            onShowOptions: () => calls.add('options'),
          ),
        ),
      ),
      boundary,
      overrides: _overrides(
        playback: PlaybackState(
          currentSong: song,
          isPlaying: true,
          position: const Duration(minutes: 1, seconds: 12),
          duration: const Duration(minutes: 3, seconds: 45),
          isShuffle: true,
          repeatMode: RepeatMode.all,
          queue: _songs,
        ),
      ),
    );
    for (final k in [
      'v2_shuffle',
      'v2_previous',
      'v2_play_pause',
      'v2_next',
      'v2_repeat',
      'v2_seek_bar',
    ]) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    await _save(tester, boundary, 'v2_player_fa.png');

    await tester.tap(find.byKey(const ValueKey('v2_queue')));
    await tester.tap(find.byKey(const ValueKey('v2_player_collapse')));
    expect(calls, ['queue', 'collapse']);

    await tester.tap(find.byKey(const ValueKey('v2_player_more')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('v2_more_sleepTimer')), findsOneWidget);
    await _save(tester, boundary, 'v2_player_more_fa.png');
  });

  testWidgets('Settings > Appearance with the v2 options', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      const SettingsCategoryScreen(
        categoryId: 'theme',
        title: 'رابط پخش‌کننده',
      ),
      boundary,
    );
    // Bring the Display section (bar style, player style) into view.
    final pill = find.text('قرص NOVA');
    await tester.scrollUntilVisible(
      pill,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 200));
    await _settle(tester);
    expect(pill, findsOneWidget);
    expect(find.text('ظاهر پخش‌کننده'), findsOneWidget);
    expect(find.text('شیشه مایع'), findsWidgets);
    await _save(tester, boundary, 'v2_settings_appearance_fa.png');
  });
}
