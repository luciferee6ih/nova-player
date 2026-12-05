import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/glass/glass_cluster.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/shell/liquid_tab_bar.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

Widget _app(Widget child, {Locale locale = const Locale('en')}) =>
    ProviderScope(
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

void main() {
  test('lens and thumb offsets mirror in RTL', () {
    expect(
      liquidLensOffset(
        position: 0,
        count: 4,
        slotWidth: 50,
        direction: TextDirection.ltr,
      ),
      0,
    );
    expect(
      liquidLensOffset(
        position: 0,
        count: 4,
        slotWidth: 50,
        direction: TextDirection.rtl,
      ),
      150,
    );
    expect(
      segmentThumbOffset(
        position: 1,
        count: 3,
        segmentWidth: 40,
        direction: TextDirection.rtl,
      ),
      40,
    );
  });

  test('collapsed bar is lower but never below 44', () {
    expect(liquidBarHeight(compact: false, collapse: 0), 62);
    expect(liquidBarHeight(compact: false, collapse: 1), 48);
    expect(liquidBarHeight(compact: true, collapse: 1), 44);
  });

  testWidgets('offline bar: taps, search and shrink on scroll', (t) async {
    final collapsed = ValueNotifier(false);
    var tapped = -1;
    var searched = 0;
    await t.pumpWidget(
      _app(
        Builder(
          builder: (context) => LiquidTabBar.offline(
            l10n: AppLocalizations.of(context)!,
            order: kDefaultOfflineTabOrder,
            currentIndex: 0,
            onTap: (i) => tapped = i,
            onSearch: () => searched++,
            collapsed: collapsed,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('liquid_tab_2')));
    await t.tap(find.byKey(const ValueKey('liquid_nav_search')));
    await t.pumpAndSettle();
    expect(tapped, 2);
    expect(searched, 1);

    // 1.1.2: laid out once; the fold moves the glass capsule (the first
    // GlassCluster shape) and fades the labels instead of relayouting.
    double capsule() => t
        .widget<GlassCluster>(find.byKey(const ValueKey('liquid_bar_glass')))
        .shapes()
        .first
        .height;
    bool labelVisible(String text) => find
        .ancestor(of: find.text(text), matching: find.byType(FadeTransition))
        .evaluate()
        .every((e) => (e.widget as FadeTransition).opacity.value > 0);
    final double before = capsule();
    collapsed.value = true;
    await t.pumpAndSettle();
    final double after = capsule();
    expect(after, lessThan(before));
    // Labels fade away while shrunk.
    expect(labelVisible('Home'), isFalse);
    collapsed.value = false;
    await t.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(labelVisible('Home'), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('client bar: back, tabs and search select', (t) async {
    ClientTab? tab;
    var back = 0;
    await t.pumpWidget(
      _app(
        Builder(
          builder: (context) => LiquidTabBar.client(
            l10n: AppLocalizations.of(context)!,
            current: ClientTab.search,
            onTap: (v) => tab = v,
            onBack: () => back++,
          ),
        ),
        locale: const Locale('fa'),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('client_nav_tab_radio')));
    expect(tab, ClientTab.radio);
    await t.tap(find.byKey(const ValueKey('client_nav_back')));
    expect(back, 1);
    await t.tap(find.byKey(const ValueKey('client_nav_tab_search')));
    expect(tab, ClientTab.search);
    expect(t.takeException(), isNull);
  });

  testWidgets('segmented control and search field', (t) async {
    String selected = 'a';
    String typed = 'x';
    await t.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, set) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlassSegmentedControl<String>(
                segments: const [('a', 'A'), ('b', 'B'), ('c', 'C')],
                selected: selected,
                onChanged: (v) => set(() => selected = v),
              ),
              GlassSearchField(
                fieldKey: const ValueKey('f'),
                onChanged: (v) => typed = v,
              ),
            ],
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('glass_segment_2')));
    await t.pumpAndSettle();
    expect(selected, 'c');
    await t.enterText(find.byKey(const ValueKey('f')), 'hello');
    await t.pump();
    expect(typed, 'hello');
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pump();
    expect(typed, '');
    expect(find.text('hello'), findsNothing);
  });

  testWidgets('glass sheet opens with its content', (t) async {
    await t.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showGlassSheet<void>(
              context: context,
              builder: (_) => const Padding(
                padding: EdgeInsets.all(24),
                child: Text('inside'),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('inside'), findsOneWidget);
    expect(find.byType(GlassSheet), findsOneWidget);
  });
}
