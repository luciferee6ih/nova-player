// NOVA 1.2: the sliding tab capsule, the bar swap keeping both bars live,
// trending titles cleaned for display and matching, the looser cleaner
// match, albums opened as playlists, the Client shelves and the Glass bars
// setting.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/client/data/models/client_models.dart';
import 'package:nova_player/features/client/playback/client_playback.dart';
import 'package:nova_player/features/client/presentation/client_shelves.dart';
import 'package:nova_player/features/client/providers/client_pages_providers.dart';
import 'package:nova_player/features/client/sources/track_matcher.dart';
import 'package:nova_player/features/client/trending/trending_repository.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/features/settings/presentation/widgets/tiles/theme/theme_settings_tiles.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/shell/client_navbar.dart';
import 'package:nova_player/ui/android/shell/pill_navbar.dart';
import 'package:nova_player/ui/navigation/nav_appearance_provider.dart';

class _FakeSettings extends Settings {
  @override
  AppSettings build() {
    initialization = Future.value();
    return AppSettings();
  }
}

class _FakeFeatures extends NovaFeatureSettingsNotifier {
  @override
  NovaFeatureSettings build() =>
      const NovaFeatureSettings(reduceEffects: false);
}

class _MemAppearance extends NavAppearanceNotifier {
  @override
  NavAppearance build() => const NavAppearance();

  @override
  Future<void> flush() async {}
}

Widget _app(
  Widget child, {
  Locale locale = const Locale('fa'),
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: [settingsProvider.overrideWith(_FakeSettings.new), ...overrides],
  child: MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      backgroundColor: Colors.black,
      body: Align(alignment: Alignment.bottomCenter, child: child),
    ),
  ),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

/// Center x of the selection capsule.
double _capsuleX(WidgetTester tester) =>
    tester.getCenter(find.byKey(const ValueKey('pill_capsule'))).dx;

void main() {
  group('sliding capsule', () {
    Widget bar(int index, {bool reduce = false, Locale? locale}) => _app(
      PillNavbar(
        currentIndex: index,
        onTap: (_) {},
        onSearch: () {},
        reduceEffects: reduce,
      ),
      locale: locale ?? const Locale('en'),
    );

    testWidgets('springs to the tapped tab, passing through the middle', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(bar(0));
      final home = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_0')),
      );
      final client = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_3')),
      );
      expect(_capsuleX(tester), moreOrLessEquals(home.dx, epsilon: 0.5));
      expect(find.byKey(const ValueKey('pill_capsule')), findsOneWidget);

      await tester.pumpWidget(bar(3));
      await tester.pump(const Duration(milliseconds: 60));
      final mid = _capsuleX(tester);
      expect(mid, greaterThan(home.dx + 5));
      expect(mid, lessThan(client.dx - 5));

      await tester.pumpAndSettle();
      expect(_capsuleX(tester), moreOrLessEquals(client.dx, epsilon: 0.5));
    });

    testWidgets('mirrors in Persian (first tab on the right)', (tester) async {
      _phone(tester);
      await tester.pumpWidget(bar(0, locale: const Locale('fa')));
      final home = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_0')),
      );
      expect(_capsuleX(tester), moreOrLessEquals(home.dx, epsilon: 0.5));
      await tester.pumpWidget(bar(2, locale: const Locale('fa')));
      await tester.pumpAndSettle();
      final library = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_2')),
      );
      expect(_capsuleX(tester), moreOrLessEquals(library.dx, epsilon: 0.5));
      expect(library.dx, lessThan(home.dx));
    });

    testWidgets('jumps at once with Reduce effects', (tester) async {
      _phone(tester);
      await tester.pumpWidget(bar(0, reduce: true));
      await tester.pumpWidget(bar(2, reduce: true));
      await tester.pump();
      final library = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_2')),
      );
      expect(_capsuleX(tester), moreOrLessEquals(library.dx, epsilon: 0.5));
    });

    testWidgets('the Client bar has its own capsule too', (tester) async {
      _phone(tester);
      Widget cbar(ClientTab t) => _app(
        ClientNavbar(current: t, onTap: (_) {}, onBack: () {}),
        locale: const Locale('en'),
      );
      await tester.pumpWidget(cbar(ClientTab.home));
      await tester.pumpWidget(cbar(ClientTab.search));
      await tester.pumpAndSettle();
      final search = tester.getCenter(
        find.byKey(const ValueKey('client_nav_tab_search')),
      );
      expect(_capsuleX(tester), moreOrLessEquals(search.dx, epsilon: 0.5));
    });
  });

  group('bar swap', () {
    Widget switcher(bool client, int offlineIndex) => _app(
      BottomBarSwitcher(
        clientMode: client,
        offlineBar: PillNavbar(
          currentIndex: offlineIndex,
          onTap: (_) {},
          onSearch: () {},
        ),
        clientBar: ClientNavbar(
          current: ClientTab.home,
          onTap: (_) {},
          onBack: () {},
        ),
      ),
      locale: const Locale('en'),
    );

    testWidgets('the leaving offline bar still springs onto Client', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(switcher(false, 0));
      final client = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_3')),
      );
      // The shell sets the offline bar's index to Client as it swaps.
      await tester.pumpWidget(switcher(true, 3));
      await tester.pump(const Duration(milliseconds: 120));
      // Mid-swap both bars are on screen and the arriving one slides in
      // from the side.
      expect(find.byType(PillNavbar), findsOneWidget);
      expect(find.byType(ClientNavbar), findsOneWidget);
      final capsules = find.byKey(const ValueKey('pill_capsule'));
      expect(capsules, findsNWidgets(2));
      await tester.pumpAndSettle();
      // Settled: the offline bar is offstage (not painted, not tappable).
      expect(find.byType(PillNavbar), findsNothing);
      expect(
        find.byType(PillNavbar, skipOffstage: false),
        findsOneWidget,
        reason: 'kept alive offstage',
      );
      // Coming back: the offline bar's capsule left off on Client.
      await tester.pumpWidget(switcher(false, 3));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byKey(const ValueKey('pill_capsule')).first).dx,
        moreOrLessEquals(client.dx, epsilon: 0.5),
      );
    });
  });

  group('trending titles', () {
    test('Telegram links and handles never show; remixes stay remixes', () {
      const vegas = TrendingItem(
        rank: 3,
        title: 'Vegas',
        artist: 'T.ME/WENZONE_GR',
      );
      final d = TrendingDisplay.of(vegas);
      expect(d.title, 'Vegas');
      expect(d.artist, isNot(contains('T.ME')));

      const remix = TrendingItem(
        rank: 1,
        title: "I'm So Sorry REMIX BY MAHAN ONIX",
        artist: 'BIG SHAGGY x MAHDIYAR • https://t.me/mp3probot',
      );
      final r = TrendingDisplay.of(remix);
      expect(r.title, "I'm So Sorry");
      expect(r.artist, 'BIG SHAGGY, MAHDIYAR');
      expect(r.isRemix, isTrue);
      expect(r.remixBy, 'MAHAN ONIX');
      final track = trackForTrending(remix);
      expect(track.title, "I'm So Sorry (Remix)");
      expect(track.primaryArtist, 'BIG SHAGGY');
      expect(track.isPlayable, isFalse); // matched when it plays
    });

    test('"Artist - Title" uploads are split', () {
      const item = TrendingItem(
        rank: 4,
        title: 'Reza Bahram - Divaneh [Lyric Video]',
        artist: '',
      );
      final d = TrendingDisplay.of(item);
      expect(d.title, 'Divaneh');
      expect(d.artist, 'Reza Bahram');
    });
  });

  group('matcher fallback with the title cleaner', () {
    ClientTrack yt(String title, String artist, String id) => ClientTrack(
      title: title,
      artists: [ClientArtistRef(artist)],
      ytVideoId: id,
      source: ClientSource.ytm,
    );

    test('accepts a close title for a row without ids', () async {
      final queries = <String>[];
      final matcher = TrackMatcher(
        searchSongs: (q) async {
          queries.add(q);
          return [
            yt('Something Else', 'Someone', 'x1'),
            yt('Divaneh (Official Audio)', 'Reza Bahram', 'good'),
          ];
        },
      );
      final target = unmatchedTrack(title: 'Divaneh', artist: 'Reza Bahram');
      final m = await matcher.match(target);
      expect(m?.ytVideoId, 'good');
      // Cached by cleaned title + artist: no second search.
      final n = queries.length;
      await matcher.match(target);
      expect(queries.length, n);
    });

    test('never swaps a remix for the original', () {
      final target = unmatchedTrack(
        title: "I'm So Sorry (Remix)",
        artist: 'BIG SHAGGY',
      );
      expect(
        TrackMatcher.looseBest(target, [
          yt("I'm So Sorry", 'BIG SHAGGY', 'orig'),
        ]),
        isNull,
      );
      expect(
        TrackMatcher.looseBest(target, [
          yt("I'm So Sorry (Remix)", 'BIG SHAGGY', 'rmx'),
        ])?.ytVideoId,
        'rmx',
      );
    });
  });

  group('albums on the playlist page', () {
    test('by the backing playlist, else the album id', () {
      const a = ClientAlbum(
        title: 'Taghdir',
        artists: [ClientArtistRef('Shadmehr Aghili')],
        year: '2024',
        ytPlaylistId: 'OLAK5uy_x',
        ytBrowseId: 'MPREb_y',
        source: ClientSource.ytm,
      );
      final p = clientPlaylistForAlbum(a)!;
      expect(p.ytBrowseId, 'VLOLAK5uy_x');
      expect(p.subtitle, 'Shadmehr Aghili · 2024');
      expect(clientPlaylistKeyOf(p)?.id, 'VLOLAK5uy_x');

      const b = ClientAlbum(
        title: 'B',
        ytBrowseId: 'MPREb_z',
        source: ClientSource.ytm,
      );
      expect(clientPlaylistForAlbum(b)!.ytBrowseId, 'MPREb_z');
      const c = ClientAlbum(title: 'C', source: ClientSource.ytm);
      expect(clientPlaylistForAlbum(c), isNull);
    });
  });

  group('shelves', () {
    testWidgets('quick grid: 4 rows per column, lazily built', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          ClientQuickGrid(
            itemCount: 40,
            itemBuilder: (context, i) =>
                Text('row $i', key: ValueKey('row_$i')),
          ),
          locale: const Locale('en'),
        ),
      );
      expect(
        tester.getSize(find.byType(ClientQuickGrid)).height,
        4 * kClientQuickRowHeight,
      );
      expect(find.byKey(const ValueKey('row_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('row_3')), findsOneWidget);
      // Far columns are not built until scrolled to.
      expect(find.byKey(const ValueKey('row_39')), findsNothing);
    });

    testWidgets('card shelf reports taps by index', (tester) async {
      _phone(tester);
      final taps = <int>[];
      await tester.pumpWidget(
        _app(
          ClientCardShelf(
            cards: const [
              ClientCardData(title: 'One'),
              ClientCardData(title: 'Two', rank: 2),
            ],
            onTap: taps.add,
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.tap(find.text('Two'));
      expect(taps, [1]);
      expect(find.text('2'), findsOneWidget); // the rank badge
    });
  });

  group('Glass bars setting', () {
    testWidgets('switches the glass look of both bars', (tester) async {
      _phone(tester);
      late WidgetRef captured;
      await tester.pumpWidget(
        _app(
          Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const Material(child: GlassBarsTile());
            },
          ),
          overrides: [
            navAppearanceProvider.overrideWith(_MemAppearance.new),
            novaFeatureSettingsProvider.overrideWith(_FakeFeatures.new),
          ],
        ),
      );
      expect(captured.read(navAppearanceProvider).glassEnabled, isFalse);
      await tester.tap(find.byKey(const ValueKey('settings_glass_bars')));
      await tester.pump(NavAppearanceNotifier.saveDelay * 2);
      expect(captured.read(navAppearanceProvider).glassEnabled, isTrue);
    });
  });
}
