import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_motion.dart';
import 'package:nova_player/core/services/audio/audio_route_service.dart';
import 'package:nova_player/core/theme/theme_gate.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/player/expanded/immersive_player_layout.dart';
import 'package:nova_player/ui/android/player/expanded/player_output_volume.dart';
import 'package:nova_player/ui/android/shell/android_main_screen.dart';
import 'package:nova_player/ui/android/shell/liquid_tab_bar.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

Widget _app(
  Widget child, {
  Locale locale = const Locale('en'),
  Alignment align = Alignment.center,
}) => ProviderScope(
  child: MaterialApp(
    locale: locale,
    theme: ThemeData.dark(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      backgroundColor: Colors.black,
      body: Align(alignment: align, child: child),
    ),
  ),
);

const _codec = StandardMethodCodec();

/// Native -> Dart call on the audio route channel (as the observer sends).
Future<void> _native(WidgetTester tester, String method, Object? args) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    AudioRouteService.channel.name,
    _codec.encodeMethodCall(MethodCall(method, args)),
    (_) {},
  );
}

void main() {
  group('light mode gated off', () {
    test('the gate is off and every saved choice runs dark', () {
      expect(kLightThemeEnabled, isFalse);
      for (final m in AppThemeMode.values) {
        expect(effectiveThemeMode(m), ThemeMode.dark, reason: m.name);
      }
    });
  });

  group('media volume', () {
    late List<MethodCall> calls;
    late int current;

    setUp(() {
      AudioRouteService.instance.resetForTest();
      AudioRouteService.supported = () => true;
      calls = [];
      current = 5;
    });

    tearDown(() {
      AudioRouteService.instance.resetForTest();
    });

    void mock(WidgetTester tester) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        AudioRouteService.channel,
        (call) async {
          calls.add(call);
          switch (call.method) {
            case 'getVolume':
              return {'current': current, 'max': 15};
            case 'getRoute':
              return {'kind': 'speaker', 'name': null};
            case 'setVolume':
              current = call.arguments as int;
              return {'current': current, 'max': 15};
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          AudioRouteService.channel,
          null,
        ),
      );
    }

    VolumeSliderPainter painter(WidgetTester tester) {
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byKey(const ValueKey('immersive_volume')),
          matching: find.byType(CustomPaint),
        ),
      );
      return paint.painter! as VolumeSliderPainter;
    }

    Widget row({TextDirection dir = TextDirection.ltr}) => SizedBox(
      width: 360,
      child: Directionality(
        textDirection: dir,
        child: const MediaVolumeRow(ink: Colors.white, inkMuted: Colors.white70),
      ),
    );

    testWidgets('reads the phone volume on open and shows fill + thumb', (
      tester,
    ) async {
      mock(tester);
      await tester.pumpWidget(_app(row()));
      await tester.pumpAndSettle();
      expect(calls.map((c) => c.method), containsAll(['getVolume', 'listen']));
      expect(painter(tester).fraction, closeTo(5 / 15, 1e-6));

      // The painter draws a thumb: its centre moves with the level.
      expect(
        VolumeSliderPainter.thumbX(0.5, 300),
        greaterThan(VolumeSliderPainter.thumbX(0.2, 300)),
      );
      final recorder = ui.PictureRecorder();
      painter(tester).paint(Canvas(recorder), const Size(300, 32));
      recorder.endRecording().dispose();
    });

    testWidgets('dragging sets STREAM_MUSIC; ends set mute / full', (
      tester,
    ) async {
      mock(tester);
      await tester.pumpWidget(_app(row()));
      await tester.pumpAndSettle();
      final Rect bar = tester.getRect(
        find.byKey(const ValueKey('immersive_volume')),
      );
      await tester.dragFrom(
        bar.centerLeft + const Offset(4, 0),
        Offset(bar.width - 8, 0),
      );
      await tester.pumpAndSettle();
      final sets = calls.where((c) => c.method == 'setVolume').toList();
      expect(sets, isNotEmpty);
      expect(sets.last.arguments, 15);
      expect(painter(tester).fraction, closeTo(1, 1e-6));

      await tester.tap(find.byKey(const ValueKey('immersive_volume_min')));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'setVolume');
      expect(calls.last.arguments, 0);
      expect(painter(tester).fraction, 0);
      expect(find.byIcon(LucideIcons.volumeX), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('immersive_volume_max')));
      await tester.pumpAndSettle();
      expect(calls.last.arguments, 15);
    });

    testWidgets('follows the hardware keys (native onVolume)', (tester) async {
      mock(tester);
      await tester.pumpWidget(_app(row()));
      await tester.pumpAndSettle();
      await _native(tester, 'onVolume', {'current': 12, 'max': 15});
      await tester.pumpAndSettle();
      expect(painter(tester).fraction, closeTo(12 / 15, 1e-6));
      await _native(tester, 'onVolume', {'current': 3, 'max': 15});
      // Glides there (intermediate frame), then lands.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final double mid = painter(tester).fraction;
      expect(mid, lessThan(12 / 15));
      expect(mid, greaterThan(3 / 15));
      await tester.pumpAndSettle();
      expect(painter(tester).fraction, closeTo(3 / 15, 1e-6));
    });

    testWidgets('right to left: fills from the right', (tester) async {
      mock(tester);
      await tester.pumpWidget(_app(row(dir: TextDirection.rtl)));
      await tester.pumpAndSettle();
      expect(painter(tester).rtl, isTrue);
      final Rect bar = tester.getRect(
        find.byKey(const ValueKey('immersive_volume')),
      );
      // A tap near the left end is near full volume in RTL.
      await tester.tapAt(bar.centerLeft + const Offset(10, 0));
      await tester.pumpAndSettle();
      expect(
        calls.lastWhere((c) => c.method == 'setVolume').arguments,
        greaterThanOrEqualTo(14),
      );
      // Mute sits at the start (right) in RTL.
      expect(
        tester.getCenter(find.byKey(const ValueKey('immersive_volume_min'))).dx,
        greaterThan(bar.right),
      );
      expect(
        VolumeSliderPainter.thumbX(1, 300, rtl: true),
        lessThan(VolumeSliderPainter.thumbX(0, 300, rtl: true)),
      );
    });

    testWidgets('stops listening when the player goes', (tester) async {
      mock(tester);
      await tester.pumpWidget(_app(row()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(const SizedBox()));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'cancel');
    });
  });

  group('output device', () {
    setUp(() {
      AudioRouteService.instance.resetForTest();
      AudioRouteService.supported = () => true;
    });
    tearDown(() => AudioRouteService.instance.resetForTest());

    testWidgets('shows the live route: phone, wired, Bluetooth, car', (
      tester,
    ) async {
      String kind = 'speaker';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        AudioRouteService.channel,
        (call) async => switch (call.method) {
          'getRoute' => {'kind': kind, 'name': null},
          'getVolume' => {'current': 4, 'max': 15},
          _ => null,
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          AudioRouteService.channel,
          null,
        ),
      );
      kind = 'speaker';
      await tester.pumpWidget(
        _app(
          const OutputDeviceButton(ink: Colors.white),
          locale: const Locale('fa'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('output_icon_speaker')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('output_label')), findsNothing);

      // Wired earphones plugged in (the owner's case).
      await _native(tester, 'onRoute', {'kind': 'wired', 'name': null});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Cross-fading: both icons for a moment.
      expect(find.byKey(const ValueKey('output_icon_wired')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('output_icon_speaker')), findsNothing);
      expect(find.text('هدفون سیمی'), findsOneWidget);

      await _native(tester, 'onRoute', {
        'kind': 'bluetooth',
        'name': 'Galaxy Buds2',
      });
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('output_icon_bluetooth')),
        findsOneWidget,
      );
      expect(find.text('Galaxy Buds2'), findsOneWidget);

      await _native(tester, 'onRoute', {'kind': 'car', 'name': null});
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.car), findsOneWidget);
      expect(find.text('ماشین'), findsOneWidget);
    });

    test('every kind has an icon and an English label', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      for (final k in AudioRouteKind.values) {
        expect(audioRouteIcon(k), isA<IconData>());
        expect(audioRouteLabel(l10n, AudioRoute(k)), isNotEmpty);
      }
      expect(
        audioRouteLabel(l10n, const AudioRoute(AudioRouteKind.wired)),
        'Wired headphones',
      );
      expect(
        AudioRoute.fromMap({'kind': 'nonsense'}).kind,
        AudioRouteKind.speaker,
      );
    });
  });

  group('tab bar fold', () {
    Widget bar(AnimationController fold) => SizedBox(
      width: 392,
      child: Builder(
        builder: (context) => LiquidTabBar.offline(
          l10n: AppLocalizations.of(context)!,
          order: const [OfflineTab.home, OfflineTab.replay, OfflineTab.library],
          currentIndex: 0,
          onTap: (_) {},
          onSearch: () {},
          collapsed: ValueNotifier(false),
          collapseAnimation: fold,
          dockedCenter: const ColoredBox(
            key: ValueKey('test_docked'),
            color: Colors.red,
          ),
        ),
      ),
    );

    for (final rtl in [false, true]) {
      testWidgets('one controller drives the three-piece fold, rtl $rtl', (
        tester,
      ) async {
        final fold = AnimationController(
          vsync: const TestVSync(),
          duration: NovaMotion.barFold,
        );
        addTearDown(fold.dispose);
        await tester.pumpWidget(
          _app(
            bar(fold),
            locale: Locale(rtl ? 'fa' : 'en'),
            align: Alignment.bottomCenter,
          ),
        );
        final tabs = find.byKey(const ValueKey('liquid_tabs_piece'));
        final double fullW = tester.getSize(tabs).width;
        expect(find.byKey(const ValueKey('liquid_docked_piece')), findsNothing);

        // Folding: an intermediate frame exists (width between the ends).
        fold.animateTo(1, curve: NovaMotion.fold);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        final double midW = tester.getSize(tabs).width;
        expect(fold.value, inExclusiveRange(0.0, 1.0));
        expect(midW, lessThan(fullW));
        await tester.pumpAndSettle();
        final double foldedW = tester.getSize(tabs).width;
        expect(midW, greaterThan(foldedW));
        expect(foldedW, liquidDockedHeight(compact: false));
        final docked = find.byKey(const ValueKey('liquid_docked_piece'));
        expect(docked, findsOneWidget);
        expect(find.byKey(const ValueKey('liquid_current_tab')), findsOneWidget);
        // Current tab at the start, search at the end, the mini player
        // between, mirrored in RTL.
        final double tabX = tester.getCenter(tabs).dx;
        final double miniX = tester.getCenter(docked).dx;
        final double searchX = tester
            .getCenter(find.byKey(const ValueKey('liquid_nav_search')))
            .dx;
        if (rtl) {
          expect(tabX, greaterThan(miniX));
          expect(miniX, greaterThan(searchX));
        } else {
          expect(tabX, lessThan(miniX));
          expect(miniX, lessThan(searchX));
        }

        // Opening back: never wider than full (no overshoot), ends full.
        fold.animateTo(0, curve: NovaMotion.fold);
        double widest = 0;
        for (int i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final double w = tester.getSize(tabs).width;
          if (w > widest) widest = w;
        }
        await tester.pumpAndSettle();
        expect(widest, lessThanOrEqualTo(fullW + 0.01));
        expect(tester.getSize(tabs).width, closeTo(fullW, 0.01));
        expect(find.byKey(const ValueKey('liquid_docked_piece')), findsNothing);
      });
    }

    test('the fold curve never leaves 0..1', () {
      for (int i = 0; i <= 100; i++) {
        final double v = NovaMotion.fold.transform(i / 100);
        expect(v, inInclusiveRange(0.0, 1.0));
      }
    });

    test('mini player docks onto the middle piece (mirrored in RTL)', () {
      const Size screen = Size(392.7, 872.7);
      final Rect from = dockedMiniFromRect(
        screen: screen,
        systemBottom: 16,
        compact: false,
      );
      final Rect ltr = dockedMiniToRect(
        screen: screen,
        systemBottom: 16,
        compact: false,
        rtl: false,
      );
      final Rect rtl = dockedMiniToRect(
        screen: screen,
        systemBottom: 16,
        compact: false,
        rtl: true,
      );
      expect(ltr.width, lessThan(from.width));
      expect(ltr.top, greaterThan(from.bottom - 1));
      expect(ltr.width, closeTo(rtl.width, 1e-6));
      // Same gap from the two screen edges, mirrored.
      expect(ltr.left, closeTo(screen.width - rtl.right, 1e-6));
    });
  });

  group('immersive cover fade', () {
    testWidgets('one smooth alpha ramp: no strips, no steps', (tester) async {
      await tester.runAsync(() async {
        // A plain white cover: whatever the fade does shows in alpha.
        final rec = ui.PictureRecorder();
        Canvas(rec).drawRect(
          const Rect.fromLTWH(0, 0, 64, 64),
          Paint()..color = Colors.white,
        );
        final src = await rec.endRecording().toImage(64, 64);
        const Size size = Size(120, 400);
        final out = ui.PictureRecorder();
        MatteCoverPainter.paintMatte(Canvas(out), size, src);
        final img = await out.endRecording().toImage(120, 400);
        final data = (await img.toByteData())!;
        int alphaAt(int y) => data.getUint8((y * 120 + 60) * 4 + 3);
        final int fadeTop = (400 * kImmersiveFadeFrom).floor();
        expect(alphaAt(10), 255);
        expect(alphaAt(fadeTop - 2), 255);
        expect(alphaAt(399), lessThan(12));
        int biggestStep = 0;
        for (int y = fadeTop; y < 399; y++) {
          final int a = alphaAt(y), b = alphaAt(y + 1);
          // Never goes back up (a strip would), never jumps.
          expect(b, lessThanOrEqualTo(a + 1), reason: 'row $y');
          if (a - b > biggestStep) biggestStep = a - b;
        }
        expect(biggestStep, lessThan(12));
        img.dispose();
        src.dispose();
      });
    });
  });
}
