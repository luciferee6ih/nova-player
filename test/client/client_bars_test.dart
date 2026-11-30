// v2 second bar: the Client bar (Home, Explore, Radio, Library, Search and
// the way back), the swap between the two bars, system Back in Client, the
// bar customisation (persisted shape) and the classic bar's Client tab.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/providers/navigation_provider.dart';
import 'package:nova_player/features/client/providers/client_nav_provider.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/features/settings/presentation/widgets/settings_widgets.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/shell/client_navbar.dart';
import 'package:nova_player/ui/android/shell/pill_navbar.dart';
import 'package:nova_player/ui/android/shell/premium_navbar.dart';
import 'package:nova_player/ui/navigation/nav_appearance_provider.dart';

class _FakeSettings extends Settings {
  @override
  AppSettings build() {
    initialization = Future.value();
    return AppSettings();
  }
}

Widget _app(Widget child, {Locale locale = const Locale('fa')}) =>
    ProviderScope(
      overrides: [settingsProvider.overrideWith(_FakeSettings.new)],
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

void main() {
  group('Client bar', () {
    testWidgets('five tabs in Persian, the back button at the start (RTL)', (
      tester,
    ) async {
      _phone(tester);
      final taps = <ClientTab>[];
      var back = 0;
      await tester.pumpWidget(
        _app(
          ClientNavbar(
            current: ClientTab.explore,
            onTap: taps.add,
            onBack: () => back++,
          ),
        ),
      );
      for (final t in ClientTab.values) {
        expect(
          find.byKey(ValueKey('client_nav_tab_${t.name}')),
          findsOneWidget,
        );
      }
      for (final label in ['خانه', 'اکسپلور', 'رادیو', 'کتابخانه']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('جست‌وجو'), findsOneWidget);
      expect(find.text('آفلاین'), findsOneWidget);

      // Right to left: the back button is on the right, Home is the
      // right-most tab and Search the left-most.
      final backBox = tester.getRect(
        find.byKey(const ValueKey('client_nav_back')),
      );
      final home = tester.getRect(
        find.byKey(const ValueKey('client_nav_tab_home')),
      );
      final search = tester.getRect(
        find.byKey(const ValueKey('client_nav_tab_search')),
      );
      expect(backBox.left, greaterThan(home.right));
      expect(home.left, greaterThan(search.right));

      // The selected tab is green.
      final exploreLabel = tester.widget<Text>(find.text('اکسپلور'));
      expect(exploreLabel.style?.color, kNovaGreen);

      await tester.tap(find.byKey(const ValueKey('client_nav_tab_radio')));
      await tester.tap(find.byKey(const ValueKey('client_nav_back')));
      expect(taps, [ClientTab.radio]);
      expect(back, 1);
    });

    testWidgets('left to right in English, labels can be hidden', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          ClientNavbar(
            current: ClientTab.home,
            onTap: (_) {},
            onBack: () {},
            look: const PillBarLook(showLabels: false),
          ),
          locale: const Locale('en'),
        ),
      );
      final backBox = tester.getRect(
        find.byKey(const ValueKey('client_nav_back')),
      );
      final home = tester.getRect(
        find.byKey(const ValueKey('client_nav_tab_home')),
      );
      expect(backBox.right, lessThan(home.left));
      expect(find.text('Explore'), findsNothing);
      expect(find.text('Offline'), findsNothing);
      // Still announced for screen readers.
      expect(find.bySemanticsLabel('Explore'), findsOneWidget);
    });

    testWidgets('glass look: one grouped blur per bar, in its own layer', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          ClientNavbar(
            current: ClientTab.home,
            onTap: (_) {},
            onBack: () {},
            look: const PillBarLook(glass: true, blurSigma: 12),
          ),
        ),
      );
      expect(find.byType(BackdropGroup), findsOneWidget);
      // The pill and the back button share the group's backdrop read.
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(
        find.ancestor(
          of: find.byType(BackdropGroup),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );

      // Solid look: no blur at all.
      await tester.pumpWidget(
        _app(
          ClientNavbar(current: ClientTab.home, onTap: (_) {}, onBack: () {}),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
    });
  });

  group('bar swap', () {
    Widget switcher(bool client, {bool instant = false}) => _app(
      BottomBarSwitcher(
        clientMode: client,
        instant: instant,
        offlineBar: PillNavbar(currentIndex: 3, onTap: (_) {}, onSearch: () {}),
        clientBar: ClientNavbar(
          current: ClientTab.home,
          onTap: (_) {},
          onBack: () {},
        ),
      ),
    );

    testWidgets('animates offline -> Client -> offline', (tester) async {
      _phone(tester);
      await tester.pumpWidget(switcher(false));
      expect(find.byType(PillNavbar), findsOneWidget);
      expect(find.byType(ClientNavbar), findsNothing);

      await tester.pumpWidget(switcher(true));
      await tester.pump(const Duration(milliseconds: 100));
      // Mid-swap both are there; only the arriving bar takes taps.
      expect(find.byType(PillNavbar), findsOneWidget);
      expect(find.byType(ClientNavbar), findsOneWidget);
      final ignoring = tester
          .widgetList<IgnorePointer>(
            find.ancestor(
              of: find.byType(PillNavbar),
              matching: find.byType(IgnorePointer),
            ),
          )
          .any((w) => w.ignoring);
      expect(ignoring, isTrue);

      await tester.pumpAndSettle();
      expect(find.byType(PillNavbar), findsNothing);
      expect(find.byType(ClientNavbar), findsOneWidget);

      await tester.pumpWidget(switcher(false));
      await tester.pumpAndSettle();
      expect(find.byType(PillNavbar), findsOneWidget);
      expect(find.byType(ClientNavbar), findsNothing);
    });

    testWidgets('instant with Reduce effects', (tester) async {
      _phone(tester);
      await tester.pumpWidget(switcher(false, instant: true));
      await tester.pumpWidget(switcher(true, instant: true));
      await tester.pump();
      expect(find.byType(PillNavbar), findsNothing);
      expect(find.byType(ClientNavbar), findsOneWidget);
    });

    testWidgets('both bars have the same height (the mini player stays)', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(switcher(false));
      final offline = tester.getSize(find.byType(PillNavbar)).height;
      await tester.pumpWidget(switcher(true));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ClientNavbar)).height, offline);
    });
  });

  group('system Back and leaving Client', () {
    test('a Client page goes to Client Home first, then leaves', () {
      expect(
        clientBackStep(inClient: true, tab: ClientTab.radio),
        ClientBackStep.toClientHome,
      );
      expect(
        clientBackStep(inClient: true, tab: ClientTab.home),
        ClientBackStep.leaveClient,
      );
      expect(
        clientBackStep(inClient: false, tab: ClientTab.search),
        ClientBackStep.notInClient,
      );
    });

    test('leaveClient returns to the offline tab the user came from', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final nav = c.read(appNavigationProvider.notifier);
      nav.setItem(NavItem.songs);
      nav.setItem(NavItem.client);
      expect(c.read(appNavigationProvider).activeItem, NavItem.client);
      nav.leaveClient();
      expect(c.read(appNavigationProvider).activeItem, NavItem.songs);

      // From Home (whose history is empty) it lands on Home.
      nav.setItem(NavItem.home);
      nav.setItem(NavItem.client);
      nav.leaveClient();
      expect(c.read(appNavigationProvider).activeItem, NavItem.home);

      // Outside Client it does nothing.
      nav.setItem(NavItem.library);
      nav.leaveClient();
      expect(c.read(appNavigationProvider).activeItem, NavItem.library);
    });

    test('the Client page survives a trip to the offline bar', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(clientTabProvider.notifier).set(ClientTab.library);
      c.read(appNavigationProvider.notifier)
        ..setItem(NavItem.client)
        ..leaveClient()
        ..setItem(NavItem.client);
      expect(c.read(clientTabProvider), ClientTab.library);
    });
  });

  group('bar customisation', () {
    test('round-trips and starts on glass', () {
      expect(NavAppearance.initial.glassEnabled, isTrue);
      final a = NavAppearance.initial.copyWith(
        showLabels: false,
        blurSigma: 20,
        tintOpacity: 0.3,
        cornerRadius: 18,
        offlineTabOrder: const [
          OfflineTab.client,
          OfflineTab.home,
          OfflineTab.library,
          OfflineTab.replay,
        ],
      );
      expect(NavAppearance.fromJson(a.toJson()), a);
    });

    test('malformed stored values fall back safely', () {
      final s = NavAppearance.fromJson({
        'glassEnabled': 'yes',
        'blurSigma': 999,
        'tintOpacity': double.nan,
        'cornerRadius': 'x',
        // Client missing / a tab twice: the default order comes back.
        'offlineTabOrder': ['home', 'home', 'replay', 'library'],
      });
      expect(s.glassEnabled, isTrue);
      expect(s.blurSigma, 24);
      expect(s.tintOpacity, NavAppearance.initial.tintOpacity);
      expect(s.cornerRadius, NavAppearance.initial.cornerRadius);
      expect(s.offlineTabOrder, kDefaultOfflineTabOrder);
    });

    test('the look is solid while effects are reduced', () {
      const a = NavAppearance(glassEnabled: true, showLabels: false);
      expect(PillBarLook.resolve(a, reduceEffects: false).glass, isTrue);
      final reduced = PillBarLook.resolve(a, reduceEffects: true);
      expect(reduced.glass, isFalse);
      expect(reduced.showLabels, isFalse);
    });

    test('changes apply at once; tab slots map to the right tabs', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final next = NavAppearance.initial.copyWith(
        offlineTabOrder: const [
          OfflineTab.client,
          OfflineTab.library,
          OfflineTab.replay,
          OfflineTab.home,
        ],
      );
      c.read(navAppearanceProvider.notifier).set(next);
      expect(c.read(navAppearanceProvider), next);
      expect(next.offlineTabOrder.map(navItemForOfflineTab), [
        NavItem.client,
        NavItem.library,
        NavItem.songs,
        NavItem.home,
      ]);
    });

    testWidgets('the pill follows the order; Search keeps its button', (
      tester,
    ) async {
      _phone(tester);
      final taps = <int>[];
      await tester.pumpWidget(
        _app(
          PillNavbar(
            currentIndex: 0,
            onTap: taps.add,
            onSearch: () {},
            order: const [
              OfflineTab.client,
              OfflineTab.home,
              OfflineTab.replay,
              OfflineTab.library,
            ],
          ),
          locale: const Locale('en'),
        ),
      );
      // Slot 0 is Client and selected (green).
      final client = tester.widget<Text>(find.text('Client'));
      expect(client.style?.color, kNovaGreen);
      final slot0 = tester.getCenter(
        find.byKey(const ValueKey('pill_nav_tab_0')),
      );
      expect(tester.getCenter(find.text('Client')).dx, closeTo(slot0.dx, 1));
      await tester.tap(find.text('Songs'));
      expect(taps, [2]);
      expect(find.byKey(const ValueKey('pill_nav_search')), findsOneWidget);
    });
  });

  testWidgets('the classic bar has the Client tab too', (tester) async {
    _phone(tester);
    final taps = <int>[];
    await tester.pumpWidget(
      _app(
        PremiumNavbar(currentIndex: 3, onTap: taps.add),
        locale: const Locale('en'),
      ),
    );
    // Client selected: its own section with its label; the other three
    // share one section as icons (with their names for screen readers).
    expect(find.text('Client'), findsOneWidget);
    expect(find.bySemanticsLabel('Home'), findsOneWidget);
    expect(find.bySemanticsLabel('Library'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Library'));
    expect(taps, [2]);
    expect(tester.takeException(), isNull);

    // Home selected: Client sits in the shared section and is tappable.
    await tester.pumpWidget(
      _app(
        PremiumNavbar(currentIndex: 0, onTap: taps.add),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Client'));
    expect(taps, [2, 3]);
  });

  test('Settings options are green when on', () {
    final t = settingsTheme(ThemeData.dark());
    final on = {WidgetState.selected};
    expect(t.switchTheme.trackColor!.resolve(on), kNovaGreen);
    expect(t.sliderTheme.activeTrackColor, kNovaGreen);
    expect(t.radioTheme.fillColor!.resolve(on), kNovaGreen);
    expect(t.checkboxTheme.fillColor!.resolve(on), kNovaGreen);
    expect(t.switchTheme.trackColor!.resolve({}), isNot(kNovaGreen));
  });
}
