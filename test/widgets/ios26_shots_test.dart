// NOVA 1.4 (iOS 26 Liquid Glass) previews: Persian, dark, 1080x2400,
// Vazirmatn, rendered from the real widgets with fake data.
//
// NOVA_SHOT_DIR=/path flutter test test/widgets/ios26_shots_test.dart
// writes the PNGs; without it only the layout checks run. Covers come from
// /tmp/v2art (tools/make_covers.py), Vazirmatn from /tmp/Vazirmatn-*.ttf.
// Golden tests run on the software renderer, so the refraction lens (an
// Impeller-only shader) shows here as its frosted-blur fallback.
// ignore_for_file: unused_element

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
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:nova_player/core/glass/glass_theme.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/ui/android/shell/liquid_tab_bar.dart';
import 'package:nova_player/ui/android/shell/music_bar/premium_music_bar.dart';
import 'package:nova_player/features/library/presentation/providers/library/paged_songs_notifier.dart';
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
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/data/stars_repository.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/player/expanded/v2_player_layout.dart';
import 'package:nova_player/ui/android/player/expanded/android_expanded_player.dart';
import 'package:nova_player/ui/android/player/expanded/styled_player_layout.dart';
import 'package:nova_player/ui/android/player/expanded/player_style_picker.dart';
import 'package:nova_player/core/providers/player_expand_provider.dart';
import 'package:nova_player/ui/android/shell/pill_navbar.dart';
import 'package:nova_player/ui/android/tabs/home/android_home_tab.dart';

import 'package:nova_player/features/client/mrtehran/mrt_models.dart';
import 'package:nova_player/features/client/mrtehran/mrt_providers.dart';
import 'package:nova_player/features/client/mrtehran/mrt_repository.dart';
import 'package:nova_player/features/client/mrtehran/mrt_views.dart';
import 'package:nova_player/features/client/presentation/client_playlist_page.dart';
import 'package:nova_player/features/client/presentation/client_widgets.dart';
import 'package:nova_player/features/client/providers/client_nav_provider.dart';
import 'package:nova_player/features/client/providers/client_pages_providers.dart';
import 'package:nova_player/features/client/sources/spotify_client.dart';
import 'package:nova_player/features/settings/presentation/screens/settings_view/settings_view.dart';
import 'package:nova_player/features/settings/presentation/widgets/nav_customizer_sheet.dart';
import 'package:nova_player/ui/android/shell/client_navbar.dart';
import 'package:nova_player/ui/navigation/nav_appearance_provider.dart';

import 'package:nova_player/ui/android/tabs/library/android_library_tab.dart';
import 'package:nova_player/ui/android/tabs/search/android_search_tab.dart';
import 'package:nova_player/features/client/presentation/client_artist_page.dart';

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
  return liquidGlassTheme(
    ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
    ),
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
  _FakeSettings([this.playerStyle = 'classic']);
  final String playerStyle;
  @override
  AppSettings build() => AppSettings()..playerStyle = playerStyle;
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
        for (final (i, t)
            in (req.url.queryParameters['region'] == 'remix'
                    ? _remixRows
                    : _trendRows)
                .indexed)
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
  bool base = true,
  String playerStyle = 'classic',
}) => [
  settingsProvider.overrideWith(() => _FakeSettings(playerStyle)),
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
  if (base) feedProvider.overrideWith(_FakeFeed.new),
  clientOfflineProvider.overrideWithValue(false),
  if (base) spotifyConnectProvider.overrideWith(_FakeConnect.new),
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
        child: PillNavbar(currentIndex: index, onTap: (_) {}, onSearch: () {}),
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

const List<(String, String)> _trendRows = [
  ('Avang Asphalt Vol.6', 'DJ Meysam Saeidi • https://t.me/avang_music'),
  ('بارون (Official Video)', 'سیاوش قمیشی'),
  ('Vegas', 'T.ME/WENZONE_GR'),
  ('Reza Bahram - Divaneh [Lyric Video]', ''),
  ('2MANYNIGHTS', 'کاگان ، آرون'),
  ('شب‌های تهران', 'ماکان بند @makanband'),
  ('خاطره', 'علی یاسینی'),
  ('دیوونه', 'مهراد هیدن'),
];

const List<(String, String)> _remixRows = [
  (
    "I'm So Sorry REMIX BY MAHAN ONIX",
    'BIG SHAGGY x MAHDIYAR • https://t.me/mp3probot',
  ),
  ('Deltang Cheshat ( Remix By : Mehrab & Elliowt1 )', 'Tataloo & Shayan Yo'),
  ('میکس بیسدار سیستمی', 'DJ Sina'),
  ('Sekte (Remix)', 'Shayan Yo'),
  ('Veda 2 Remix', 'Aryanerg'),
];

ClientTrack _t(String title, String artist, int art, [int n = 0]) =>
    ClientTrack(
      title: title,
      artists: [ClientArtistRef(artist)],
      artworkUrl: _art(art),
      ytVideoId: 'vid${title.hashCode.abs()}$n',
      duration: Duration(seconds: 170 + n * 7),
      source: ClientSource.ytm,
    );

ClientPlaylist _pl(String title, String owner, int art, {String? sp}) =>
    ClientPlaylist(
      title: title,
      owner: owner,
      artworkUrl: _art(art),
      ytBrowseId: sp == null ? 'VLPL${title.hashCode.abs()}' : null,
      spotifyPlaylistId: sp,
      trackCount: 40,
      source: sp == null ? ClientSource.ytm : ClientSource.spotify,
    );

final List<ClientTrack> _quick = [
  _t('Die With A Smile', 'Lady Gaga, Bruno Mars', 1),
  _t('APT.', 'ROSÉ, Bruno Mars', 2),
  _t('Espresso', 'Sabrina Carpenter', 3),
  _t('عشق یعنی', 'سیروان خسروی', 4),
  _t('Birds of a Feather', 'Billie Eilish', 5),
  _t('دلتنگ', 'شادمهر عقیلی', 6),
  _t('Blinding Lights', 'The Weeknd', 7),
  _t('Taghdir', 'Shadmehr Aghili', 8),
];

final List<ClientSection> _homeSections = [
  ClientSection(title: 'Quick picks', items: _quick),
  ClientSection(
    title: 'فصل تعطیلات',
    subtitle: 'جوگیر شوید',
    items: [
      _pl('Christmas Hits', 'Nat King Cole Trio', 9),
      _pl('Cozy Christmas', 'Laufey', 10),
      _pl('Never-Ending Christmas', 'Michael Bublé', 11),
    ],
  ),
  ClientSection(
    title: 'آلبوم‌ها و تک‌آهنگ‌های تازه',
    items: [
      ClientAlbum(
        title: 'CINEMATIC (Deluxe)',
        artists: [ClientArtistRef('Josh Groban')],
        year: '2026',
        artworkUrl: _art(12),
        ytPlaylistId: 'OLAK5uy_a1',
        source: ClientSource.ytm,
      ),
      ClientAlbum(
        title: 'Memory Fades',
        artists: [ClientArtistRef('Buckshot Belle')],
        year: '2026',
        artworkUrl: _art(2),
        ytPlaylistId: 'OLAK5uy_a2',
        source: ClientSource.ytm,
      ),
      ClientAlbum(
        title: 'Walking Through A Wicked Wonderland',
        artists: [ClientArtistRef('Black Omen')],
        artworkUrl: _art(5),
        ytPlaylistId: 'OLAK5uy_a3',
        source: ClientSource.ytm,
      ),
    ],
  ),
  ClientSection(
    title: 'هنرمندان محبوب',
    items: [
      ClientArtist(
        name: 'Shadmehr Aghili',
        artworkUrl: _art(3),
        source: ClientSource.ytm,
      ),
      ClientArtist(
        name: 'The Weeknd',
        artworkUrl: _art(7),
        source: ClientSource.ytm,
      ),
      ClientArtist(
        name: 'Sirvan Khosravi',
        artworkUrl: _art(4),
        source: ClientSource.ytm,
      ),
    ],
  ),
];

class _FakeFeed2 extends FeedNotifier {
  @override
  Future<List<ClientSection>> build() async => _homeSections;
}

class _FakeConnected extends SpotifyConnectNotifier {
  @override
  SpotifyConnectState build() => const SpotifyConnectState(
    profile: SpotifyProfile(displayName: 'theluciferee'),
  );
}

class _FakeSearch extends SearchNotifier {
  @override
  Future<ClientSearchResults> build() async => ClientSearchResults(
    tracks: _quick.take(5).toList(),
    playlists: [
      _pl('Persian Pop Hits', 'YouTube Music', 4),
      _pl('Rap Farsi', 'NOVA', 6),
      _pl('Night Drive', 'YouTube Music', 8),
    ],
    albums: [
      ClientAlbum(
        title: 'Taghdir',
        artists: [ClientArtistRef('Shadmehr Aghili')],
        year: '2024',
        artworkUrl: _art(8),
        ytPlaylistId: 'OLAK5uy_s1',
        source: ClientSource.ytm,
      ),
    ],
    artists: [
      ClientArtist(
        name: 'Shadmehr Aghili',
        artworkUrl: _art(3),
        source: ClientSource.ytm,
      ),
    ],
  );
}

class _FakeQuery extends SearchQueryNotifier {
  @override
  String build() => 'شادمهر';
}

class _FakeClientTab extends ClientTabNotifier {
  _FakeClientTab(this.initial);
  final ClientTab initial;
  @override
  ClientTab build() => initial;
}

class _FakeAppearance extends NavAppearanceNotifier {
  _FakeAppearance(this.initial);
  final NavAppearance initial;
  @override
  NavAppearance build() => initial;
}

List<Override> _clientOverrides({
  ClientTab tab = ClientTab.home,
  bool connected = false,
  bool searching = false,
  NavAppearance appearance = NavAppearance.initial,
  NovaFeatureSettings features = const NovaFeatureSettings(
    reduceEffects: false,
  ),
  PlaybackState? playback,
}) => [
  ..._overrides(playback: playback, features: features, base: false),
  feedProvider.overrideWith(_FakeFeed2.new),
  clientTabProvider.overrideWith(() => _FakeClientTab(tab)),
  navAppearanceProvider.overrideWith(() => _FakeAppearance(appearance)),
  spotifyConnectProvider.overrideWith(
    connected ? _FakeConnected.new : _FakeConnect.new,
  ),
  spotifyPlaylistsProvider.overrideWith(
    (ref) async => [
      _pl('Liked mix', 'theluciferee', 1, sp: 'sp1'),
      _pl('Rap Farsi 2026', 'theluciferee', 6, sp: 'sp2'),
      _pl('Gym', 'theluciferee', 3, sp: 'sp3'),
    ],
  ),
  spotifyLikedProvider.overrideWith((ref) async => _quick.reversed.toList()),
  moodsProvider.overrideWith(
    (ref) async => [
      for (final (i, m) in const [
        ('Chill', 0xFF2FA4E7),
        ('Energy boosters', 0xFF1DB954),
        ('Workout', 0xFFE8115B),
        ('Focus', 0xFF8D67AB),
        ('Romance', 0xFFE91E63),
        ('Sleep', 0xFF1E3264),
        ('Party', 0xFFFF9800),
        ('Sad', 0xFF2D46B9),
      ].indexed)
        ClientMood(title: m.$1, browseId: 'FEmood$i', colorArgb: m.$2),
    ],
  ),
  clientExploreProvider.overrideWith(
    (ref) async => _homeSections.skip(1).toList(),
  ),
  clientLocalStarredProvider.overrideWithValue(
    AsyncData(_songs.take(4).toList()),
  ),
  if (searching) ...[
    searchQueryProvider.overrideWith(_FakeQuery.new),
    searchResultsProvider.overrideWith(_FakeSearch.new),
  ],
];

/// The Client section the way the shell stacks it: the page, the scrim,
/// and the Client bar.
Widget _withClientBar(ClientTab tab, {bool glass = true}) => Scaffold(
  backgroundColor: Colors.black,
  body: Stack(
    children: [
      const Positioned.fill(child: ClientHomeTab()),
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
        child: ClientNavbar(
          current: tab,
          onTap: (_) {},
          onBack: () {},
          look: PillBarLook.resolve(
            NavAppearance.initial.copyWith(glassEnabled: glass),
            reduceEffects: false,
          ),
        ),
      ),
    ],
  ),
);

// ---- v1.3 MrTehran fixtures (fake data shaped like /v1/mrt/* answers) ----

MrtTrack _mt(
  String id,
  String title,
  String artist,
  int art, {
  int sec = 214,
}) => MrtTrack(
  id: id,
  title: title,
  artist: artist,
  audio: 'https://cdnmrtehran.ir/media/mp3s/$id.mp3',
  artwork: _art(art),
  thumbnail: _art(art),
  duration: Duration(seconds: sec),
  plays: 120345,
);

MrtPlaylist _mp(String id, String name, int art) =>
    MrtPlaylist(id: id, name: name, thumbnail: _art(art), followers: 6807);

final _mrtHome = MrtHome([
  MrtShelf(
    id: 'slider',
    kind: MrtShelfKind.tracks,
    tracks: [
      _mt('S1', 'گل گل', 'فرزاد فرزین', 1),
      _mt('S2', 'بی‌خیال دنیا', 'محسن چاوشی', 2),
      _mt('S3', 'قلب من', 'شادمهر عقیلی', 3),
    ],
  ),
  MrtShelf(
    id: 'newTracks',
    kind: MrtShelfKind.tracks,
    tracks: [
      _mt('N1', 'بارون', 'رضا بهرام', 4),
      _mt('N2', 'دلم تنگه', 'محسن یگانه', 5),
      _mt('N3', 'خداحافظ', 'سیروان خسروی', 6),
      _mt('N4', 'پاییز', 'حامد همایون', 7),
      _mt('N5', 'ستاره', 'احسان خواجه‌امیری', 8),
      _mt('N6', 'بی تو', 'مسعود صادقلو', 9),
      _mt('N7', 'ماه من', 'بهنام بانی', 10),
      _mt('N8', 'رویای شیرین', 'محمد علیزاده', 11),
    ],
  ),
  MrtShelf(
    id: 'weeklyTopSongs',
    kind: MrtShelfKind.tracks,
    tracks: [
      _mt('W1', 'دلبر', 'علی یاسینی', 12),
      _mt('W2', 'عاشقانه', 'ماکان بند', 1),
      _mt('W3', 'شب آخر', 'مهراد هیدن', 2),
      _mt('W4', 'ای جان', 'حجت اشرف‌زاده', 3),
    ],
  ),
  MrtShelf(
    id: 'topPlaylists',
    kind: MrtShelfKind.playlists,
    playlists: [
      _mp('Pl1', 'کنسرت زنده', 4),
      _mp('Pl2', 'کرمانشاهی', 5),
      _mp('Pl3', 'آبان ۱۴۰۵', 6),
    ],
  ),
]);

final _mrtSearch = MrtSearchResults(
  tracks: [
    _mt('Q1', 'دلم تنگه', 'محسن یگانه', 5),
    _mt('Q2', 'بهت قول میدم', 'محسن یگانه', 7, sec: 245),
    _mt('Q3', 'ناشناس', 'محسن یگانه', 9, sec: 198),
    _mt('Q4', 'قلب تنها', 'محسن یگانه', 11, sec: 231),
  ],
  artists: [
    MrtArtist(
      id: 'Ar1',
      name: 'محسن یگانه',
      wallpaper: _art(5),
      followers: 154000,
    ),
    MrtArtist(id: 'Ar2', name: 'رضا بهرام', wallpaper: _art(4)),
  ],
  albums: [
    MrtAlbum(
      id: 'Al1',
      title: 'ناشناس',
      artist: 'محسن یگانه',
      artwork: _art(9),
    ),
  ],
  playlists: [_mp('Pl7', 'بهترین‌های یگانه', 2)],
);

final _mrtArtist = MrtArtistPage(
  artist: MrtArtist(
    id: 'Ar1',
    name: 'محسن یگانه',
    wallpaper: _art(5),
    followers: 154000,
  ),
  topSongs: _mrtSearch.tracks,
  albums: _mrtSearch.albums,
  singles: [_mt('T5', 'رهات نمی‌کنم', 'محسن یگانه', 3)],
  playlists: _mrtSearch.playlists,
  similar: [MrtArtist(id: 'Ar2', name: 'رضا بهرام', wallpaper: _art(4))],
);

final _mrtLive = [
  _mt('P1', 'قلب من (اجرای زنده)', 'شادمهر عقیلی', 3, sec: 312),
  _mt('P2', 'بارون (اجرای زنده)', 'رضا بهرام', 4, sec: 287),
  _mt('P3', 'بی تو (اجرای زنده)', 'مسعود صادقلو', 9, sec: 254),
  _mt('P4', 'ماه من (اجرای زنده)', 'بهنام بانی', 10, sec: 241),
  _mt('P5', 'دلبر (اجرای زنده)', 'علی یاسینی', 12, sec: 266),
];

List<Override> _mrtOverrides({
  ClientTab tab = ClientTab.home,
  bool searching = false,
  bool selected = true,
}) => [
  ..._clientOverrides(tab: tab, searching: searching),
  mrtRepositoryProvider.overrideWithValue(
    MrtRepository(
      baseUrl: 'https://worker.test',
      appKey: 'app',
      deviceId: () async => 'dev',
      httpClient: MockClient((_) async => http.Response('{}', 503)),
    ),
  ),
  mrtSelectedProvider.overrideWith(() => _FakeMrtSelected(selected)),
  mrtHomeProvider.overrideWith((ref) async => _mrtHome),
  mrtSearchProvider.overrideWith((ref, q) async => _mrtSearch),
  mrtArtistProvider.overrideWith((ref, id) async => _mrtArtist),
];

class _FakeMrtSelected extends MrtSelectedNotifier {
  _FakeMrtSelected(this.initial);
  final bool initial;
  @override
  bool build() => initial;
}

/// A root tab with the Liquid Glass tab bar, stacked like the shell.
Widget _withLiquidBar(
  Widget tab,
  int index, {
  ValueNotifier<bool>? collapsed,
}) => Scaffold(
  backgroundColor: Colors.black,
  body: Stack(
    children: [
      Positioned.fill(child: tab),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Builder(
          builder: (context) => LiquidTabBar.offline(
            l10n: AppLocalizations.of(context)!,
            order: kDefaultOfflineTabOrder,
            currentIndex: index,
            onTap: (_) {},
            onSearch: () {},
            collapsed: collapsed,
          ),
        ),
      ),
    ],
  ),
);

/// A busy backdrop (artwork grid) to show what the glass does to it.
Widget _artGrid() => GridView.count(
  crossAxisCount: 3,
  physics: const NeverScrollableScrollPhysics(),
  children: [
    for (int i = 1; i <= 18; i++)
      Image.file(
        File(_art((i - 1) % 12 + 1) ?? ''),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => ColoredBox(color: Colors.primaries[i % 18]),
      ),
  ],
);

Widget _label(String text) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
  child: Text(
    text,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 15,
      fontWeight: FontWeight.w800,
      shadows: [Shadow(blurRadius: 6)],
    ),
  ),
);

void main() {
  late bool hasPersianFont;

  setUpAll(() async {
    hasPersianFont = await _loadFonts();
    UiUtils.debugIsDesktopOverride = false;
    debugShaderFilterSupported = false;
  });

  tearDownAll(() {
    UiUtils.debugIsDesktopOverride = null;
    debugShaderFilterSupported = null;
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.view.padding = const FakeViewPadding(top: 66, bottom: 44);
    addTearDown(tester.view.reset);
  }

  testWidgets('phase 1: glass core', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    Widget sample(GlassQuality q, String name) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: LiquidGlass.capsule(
              quality: q,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  const Icon(Icons.graphic_eq, color: GlassTokens.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          LiquidGlass(
            quality: q,
            borderRadius: BorderRadius.circular(GlassTokens.radiusCard),
            child: const SizedBox(
              width: 96,
              height: 96,
              child: Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 44,
              ),
            ),
          ),
        ],
      ),
    );
    await _pumpApp(
      tester,
      Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(child: _artGrid()),
            SafeArea(
              child: BackdropGroup(
                child: ListView(
                  children: [
                    _label('لنز (فقط روی گوشی؛ در این پیش‌نمایش مات)'),
                    sample(GlassQuality.lens, 'شیشه مایع · لنز'),
                    _label('مات'),
                    sample(GlassQuality.blur, 'شیشه مایع · مات'),
                    _label('سبک (گوشی‌های کندتر مثل ردمی ۱۲)'),
                    sample(GlassQuality.lite, 'شیشه مایع · سبک'),
                    _label('ساده (کاهش جلوه‌ها)'),
                    sample(GlassQuality.solid, 'شیشه مایع · ساده'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      boundary,
    );
    if (!hasPersianFont) return;
    expect(find.byType(LiquidGlass), findsNWidgets(8));
    await _save(tester, boundary, 'p1_glass_core.png');
  });

  testWidgets('phase 2: home with the Liquid Glass tab bar', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      _withLiquidBar(const AndroidHomeTab(), 0),
      boundary,
      overrides: _overrides(
        features: const NovaFeatureSettings(reduceEffects: false),
      ),
    );
    if (!hasPersianFont) return;
    expect(find.byKey(const ValueKey('liquid_tab_3')), findsOneWidget);
    await _save(tester, boundary, 'p2_home_tabbar.png');
  });

  testWidgets('phase 2: bars and controls', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    final shrunk = ValueNotifier(true);
    addTearDown(shrunk.dispose);
    Widget clip(Widget bar) => Builder(
      builder: (context) => MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: bar,
      ),
    );
    await _pumpApp(
      tester,
      Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context)!;
          return Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              children: [
                Positioned.fill(child: _artGrid()),
                SafeArea(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      const GlassNavBar(
                        title: 'کتابخانه',
                        showBack: true,
                        scrollProgress: 1,
                        actions: [
                          GlassIconButton(
                            icon: Icons.more_horiz_rounded,
                            onPressed: _noop,
                          ),
                        ],
                      ),
                      _label('نوار زبانه · شیشه مایع'),
                      clip(
                        LiquidTabBar.offline(
                          l10n: l10n,
                          order: kDefaultOfflineTabOrder,
                          currentIndex: 1,
                          onTap: (_) {},
                          onSearch: () {},
                        ),
                      ),
                      _label('هنگام اسکرول (کوچک‌شده)'),
                      clip(
                        LiquidTabBar.offline(
                          l10n: l10n,
                          order: kDefaultOfflineTabOrder,
                          currentIndex: 0,
                          onTap: (_) {},
                          onSearch: () {},
                          collapsed: shrunk,
                        ),
                      ),
                      _label('نوار کلاینت'),
                      clip(
                        LiquidTabBar.client(
                          l10n: l10n,
                          current: ClientTab.explore,
                          onTap: (_) {},
                          onBack: () {},
                        ),
                      ),
                      _label('دکمه‌ها، سوییچ، کنترل بخش‌بندی، جستجو'),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                GlassButton(
                                  label: l10n.playAll,
                                  icon: Icons.play_arrow_rounded,
                                  prominent: true,
                                  onPressed: () {},
                                ),
                                const SizedBox(width: 10),
                                GlassButton(
                                  label: l10n.shuffleTitle,
                                  icon: Icons.shuffle_rounded,
                                  onPressed: () {},
                                ),
                                const Spacer(),
                                const GlassIconButton(
                                  icon: Icons.favorite_rounded,
                                  filled: true,
                                  onPressed: _noop,
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            GlassSegmentedControl<int>(
                              segments: [
                                (0, l10n.songs),
                                (1, l10n.albums),
                                (2, l10n.artists),
                              ],
                              selected: 1,
                              onChanged: (_) {},
                            ),
                            const SizedBox(height: 14),
                            GlassSearchField(
                              controller: TextEditingController(text: 'شادمهر'),
                              hintText: l10n.search,
                            ),
                          ],
                        ),
                      ),
                      GlassSection(
                        header: 'تنظیمات',
                        children: [
                          GlassListRow(
                            icon: Icons.blur_on_rounded,
                            title: l10n.glassMode,
                            subtitle: l10n.glassModeAuto,
                            chevron: true,
                            onTap: () {},
                          ),
                          GlassListRow(
                            icon: Icons.speed_rounded,
                            iconBackground: const Color(0xFFFF9F0A),
                            title: l10n.reduceEffects,
                            trailing: Switch(value: true, onChanged: (_) {}),
                          ),
                          GlassListRow(
                            icon: Icons.graphic_eq_rounded,
                            iconBackground: const Color(0xFF5E5CE6),
                            title: l10n.navbarLiquid,
                            trailing: Switch(value: false, onChanged: (_) {}),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      boundary,
    );
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p2_bars_controls.png');
  });

  testWidgets('phase 2: glass sheet', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              Positioned.fill(child: _artGrid()),
              Center(
                child: TextButton(
                  onPressed: () => showGlassSheet<void>(
                    context: context,
                    builder: (context) {
                      final l10n = AppLocalizations.of(context)!;
                      return ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                        children: [
                          for (final (icon, text) in [
                            (Icons.playlist_add_rounded, l10n.addToPlaylists),
                            (Icons.queue_music_rounded, l10n.addToQueue),
                            (Icons.share_rounded, l10n.share),
                            (Icons.info_outline_rounded, l10n.addToFavorites),
                          ])
                            ListTile(
                              leading: Icon(icon, color: Colors.white),
                              title: Text(
                                text,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  child: const Text('open'),
                ),
              ),
            ],
          ),
        ),
      ),
      boundary,
    );
    await tester.tap(find.text('open'));
    await _settle(tester);
    if (!hasPersianFont) return;
    expect(find.byType(GlassSheet), findsOneWidget);
    await _save(tester, boundary, 'p2_sheet.png');
  });

  testWidgets('phase 3: player', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    final rootKey = GlobalKey();
    final song = _songs[0]..isFavorite = true;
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
            onCollapse: () {},
            onShowLyrics: () {},
            onShowQueue: () {},
            onShowOptions: () {},
          ),
        ),
      ),
      boundary,
      overrides: _overrides(
        features: const NovaFeatureSettings(reduceEffects: false),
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
      'v2_player_collapse',
      'v2_player_more',
      'v2_play_pause',
      'v2_previous',
      'v2_next',
      'v2_shuffle',
      'v2_repeat',
      'v2_lyrics',
      'v2_queue',
      'v2_seek_bar',
    ]) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p3_player.png');
    await tester.tap(find.byKey(const ValueKey('v2_player_more')));
    await _settle(tester);
    await _save(tester, boundary, 'p3_player_more.png');
  });

  testWidgets('phase 3: player, online song', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    final rootKey = GlobalKey();
    final song = _onlineSong();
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
            onCollapse: () {},
            onShowLyrics: () {},
            onShowQueue: () {},
            onShowOptions: () {},
          ),
        ),
      ),
      boundary,
      overrides: _overrides(
        features: const NovaFeatureSettings(reduceEffects: false),
        playback: PlaybackState(
          currentSong: song,
          isPlaying: false,
          position: const Duration(seconds: 41),
          duration: const Duration(minutes: 3, seconds: 20),
          queue: [song],
        ),
      ),
    );
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p3_player_online.png');
  });

  for (final glassMini in [true, false]) {
    testWidgets('mini player over Home with the tab bar, glass $glassMini', (
      tester,
    ) async {
      phone(tester);
      final boundary = GlobalKey();
      final song = _songs[1];
      await _pumpApp(
        tester,
        Builder(
          builder: (context) {
            final double barTop = PillNavbarMetrics.totalHeight(
              compact: false,
              systemBottom: MediaQuery.paddingOf(context).bottom,
            );
            return Stack(
              children: [
                const Positioned.fill(child: Material(color: Colors.black)),
                Positioned.fill(
                  child: _withLiquidBar(const AndroidHomeTab(), 0),
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: PremiumMusicBar(restingBottom: barTop + 4),
                  ),
                ),
              ],
            );
          },
        ),
        boundary,
        overrides: [
          ..._overrides(
            features: NovaFeatureSettings(
              reduceEffects: false,
              glassMiniPlayer: glassMini,
            ),
            playback: PlaybackState(
              currentSong: song,
              isPlaying: true,
              position: const Duration(seconds: 50),
              duration: const Duration(minutes: 3, seconds: 20),
              queue: _songs,
            ),
          ),
          favoritesProvider.overrideWith((ref) => const AsyncData(<Song>[])),
        ],
      );
      // Settings > Liquid Glass mini player: off brings back the 1.3 bar.
      expect(
        find.byKey(const ValueKey('fluid_glass_rim')),
        glassMini ? findsOneWidget : findsNothing,
      );
      if (!hasPersianFont) return;
      await _save(
        tester,
        boundary,
        glassMini ? 'p3_mini_player.png' : 'p4_mini_player_classic.png',
      );
    });
  }

  // ---- Phase 4: the other screens on glass ----

  testWidgets('phase 4: home', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      _withLiquidBar(const AndroidHomeTab(), 0),
      boundary,
      overrides: _overrides(
        features: const NovaFeatureSettings(reduceEffects: false),
      ),
    );
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_home.png');
  });

  testWidgets('phase 4: library', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      _withLiquidBar(const AndroidLibraryTab(), 2),
      boundary,
      overrides: _overrides(
        features: const NovaFeatureSettings(reduceEffects: false),
      ),
    );
    expect(find.byType(LiquidGlass), findsWidgets);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_library.png');
  });

  testWidgets('phase 4: search', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      const Scaffold(backgroundColor: Colors.black, body: AndroidSearchTab()),
      boundary,
      overrides: _overrides(
        features: const NovaFeatureSettings(reduceEffects: false),
      ),
    );
    expect(find.byType(GlassSearchField), findsOneWidget);
    expect(find.byKey(const ValueKey('search_back')), findsOneWidget);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_search.png');
  });

  testWidgets('phase 4: settings', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(tester, const SettingsView(), boundary);
    expect(find.byType(LiquidGlass), findsWidgets);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_settings.png');
  });

  testWidgets('phase 4: settings, interface (player look, mini player)', (
    tester,
  ) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      const SettingsCategoryScreen(categoryId: 'theme', title: 'رابط کاربری'),
      boundary,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('settings_glass_mini_player')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('settings_back')), findsOneWidget);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_settings_interface.png');
  });

  testWidgets('phase 4: settings, now playing (four styles)', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      const SettingsCategoryScreen(
        categoryId: 'now_playing',
        title: 'در حال پخش',
      ),
      boundary,
    );
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_settings_now_playing.png');
  });

  testWidgets('phase 4: client home', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      _withClientBar(ClientTab.home),
      boundary,
      overrides: _clientOverrides(
        playback: PlaybackState(currentSong: _onlineSong()),
      ),
    );
    expect(find.byType(GlassSearchField), findsOneWidget);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_client_home.png');
  });

  testWidgets('phase 4: client playlist', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      ClientPlaylistPage(
        playlist: ClientPlaylist(
          title: 'Persian Pop Hits',
          owner: 'YouTube Music',
          artworkUrl: _art(4),
          trackCount: _quick.length,
          tracks: _quick,
          source: ClientSource.ytm,
        ),
      ),
      boundary,
      overrides: _clientOverrides(),
    );
    expect(find.byKey(const ValueKey('client_playlist_back')), findsOneWidget);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_client_playlist.png');
  });

  testWidgets('phase 4: client artist', (tester) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      ClientArtistPage(
        artist: ClientArtist(
          name: 'Shadmehr Aghili',
          artworkUrl: _art(3),
          ytBrowseId: 'UCshadmehr',
          source: ClientSource.ytm,
        ),
      ),
      boundary,
      overrides: [
        ..._clientOverrides(),
        clientArtistProvider.overrideWith(
          (ref, id) async => ClientArtist(
            name: 'Shadmehr Aghili',
            artworkUrl: _art(3),
            ytBrowseId: id,
            subtitle: '۲٫۱ میلیون مشترک',
            topTracks: _quick.take(5).toList(),
            sections: [_homeSections[2]],
            source: ClientSource.ytm,
          ),
        ),
      ],
    );
    expect(find.byKey(const ValueKey('client_artist_top')), findsOneWidget);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_client_artist.png');
  });

  testWidgets('style picker offers the four styles with the glass look', (
    tester,
  ) async {
    phone(tester);
    final boundary = GlobalKey();
    await _pumpApp(
      tester,
      const PlayerStylePickerScreen(),
      boundary,
      overrides: _overrides(
        playerStyle: 'arc',
        features: const NovaFeatureSettings(reduceEffects: false),
        playback: PlaybackState(currentSong: _songs[0], queue: _songs),
      ),
    );
    final pages = tester.widget<PageView>(find.byType(PageView));
    expect(
      (pages.childrenDelegate as SliverChildBuilderDelegate).childCount,
      4,
    );
    // Opens on the chosen style, drawn with the glass controls.
    expect(find.byKey(const ValueKey('styled_glass_play')), findsWidgets);
    if (!hasPersianFont) return;
    await _save(tester, boundary, 'p4_style_picker.png');
  });

  // Owner (1.4): the four player styles stay selectable; the Liquid Glass
  // look is applied to each instead of replacing them.
  for (final style in PlayerLayoutStyle.values) {
    testWidgets('player style ${style.name} renders with the glass look', (
      tester,
    ) async {
      phone(tester);
      final boundary = GlobalKey();
      final song = _songs[0]..isFavorite = true;
      await _pumpApp(
        tester,
        const Scaffold(
          backgroundColor: Colors.black,
          body: AndroidExpandedPlayer(),
        ),
        boundary,
        overrides:
            _expanded() +
            _overrides(
              playerStyle: style.name,
              features: const NovaFeatureSettings(reduceEffects: false),
              playback: PlaybackState(
                currentSong: song,
                isPlaying: true,
                position: const Duration(minutes: 1, seconds: 12),
                duration: const Duration(minutes: 3, seconds: 45),
                queue: _songs,
              ),
            ),
      );
      if (style == PlayerLayoutStyle.classic) {
        expect(find.byType(V2PlayerLayout), findsOneWidget);
        expect(find.byType(StyledPlayerLayout), findsNothing);
      } else {
        expect(find.byType(V2PlayerLayout), findsNothing);
        final styled = tester.widget<StyledPlayerLayout>(
          find.byType(StyledPlayerLayout),
        );
        expect(styled.style, style);
        expect(styled.glass, isTrue);
        expect(find.byKey(const ValueKey('styled_glass_play')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('styled_player_collapse')),
          findsOneWidget,
        );
      }
      if (!hasPersianFont) return;
      await _save(tester, boundary, 'p4_player_${style.name}.png');
    });
  }

  for (final style in PlayerLayoutStyle.values) {
    testWidgets('classic look keeps the v1 ${style.name} player', (
      tester,
    ) async {
      phone(tester);
      final boundary = GlobalKey();
      await _pumpApp(
        tester,
        const Scaffold(
          backgroundColor: Colors.black,
          body: AndroidExpandedPlayer(),
        ),
        boundary,
        overrides:
            _expanded() +
            _overrides(
              playerStyle: style.name,
              features: const NovaFeatureSettings(
                reduceEffects: false,
                playerDesign: PlayerDesign.classic,
              ),
              playback: PlaybackState(currentSong: _songs[1], queue: _songs),
            ),
      );
      expect(find.byType(V2PlayerLayout), findsNothing);
      expect(find.byKey(const ValueKey('styled_glass_play')), findsNothing);
      expect(
        find.byType(StyledPlayerLayout),
        style == PlayerLayoutStyle.classic ? findsNothing : findsOneWidget,
      );
    });
  }
}

void _noop() {}

/// The player fully open (its sections fade in with this progress).
List<Override> _expanded() => [
  playerExpandProgressProvider.overrideWith((ref) {
    final n = ValueNotifier<double>(1.0);
    ref.onDispose(n.dispose);
    return n;
  }),
];
