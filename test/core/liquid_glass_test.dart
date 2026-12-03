import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/glass/liquid_glass.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';

void main() {
  group('resolveGlassQuality', () {
    GlassQuality q(
      GlassMode mode, {
      bool? reduce,
      bool lowEnd = false,
      bool shader = true,
    }) => resolveGlassQuality(
      mode: mode,
      reduceEffects: reduce,
      lowEnd: lowEnd,
      shaderSupported: shader,
    );

    test('auto: lens on capable phones, blur without shader support', () {
      expect(q(GlassMode.auto), GlassQuality.lens);
      expect(q(GlassMode.auto, shader: false), GlassQuality.blur);
    });

    test('auto: slower phones never get live glass (1.5)', () {
      expect(q(GlassMode.auto, lowEnd: true), GlassQuality.solid);
      // Even with Reduce effects turned off: Frosted / Lens are opt-in.
      expect(q(GlassMode.auto, reduce: false, lowEnd: true), GlassQuality.solid);
    });

    test('auto: the user\'s Reduce effects makes it solid', () {
      expect(q(GlassMode.auto, reduce: true), GlassQuality.solid);
      expect(q(GlassMode.auto, reduce: false), GlassQuality.lens);
    });

    test('explicit modes', () {
      expect(q(GlassMode.solid), GlassQuality.solid);
      expect(q(GlassMode.blur), GlassQuality.blur);
      expect(q(GlassMode.blur, lowEnd: true), GlassQuality.lite);
      expect(q(GlassMode.lens, shader: false), GlassQuality.blur);
      expect(q(GlassMode.lens, reduce: true), GlassQuality.lens);
    });
  });

  test('glassMode round-trips through json and defaults to auto', () {
    const s = NovaFeatureSettings(glassMode: GlassMode.solid);
    expect(NovaFeatureSettings.fromJson(s.toJson()).glassMode, GlassMode.solid);
    expect(NovaFeatureSettings.fromJson(const {}).glassMode, GlassMode.auto);
    expect(GlassMode.fromName('bogus'), GlassMode.auto);
  });

  test('glass colours: readable on-glass colours per brightness', () {
    final dark = GlassColors.resolve(brightness: Brightness.dark);
    final light = GlassColors.resolve(brightness: Brightness.light);
    expect(dark.onGlass, Colors.white);
    expect(light.onGlass.computeLuminance(), lessThan(0.05));
    expect(dark.solid.a, closeTo(GlassTokens.solidOpacity, 0.01));
    // Adaptive tint takes a little of the content behind.
    final red = GlassColors.resolve(
      brightness: Brightness.dark,
      backdrop: const Color(0xFFFF0000),
    );
    expect(red.tint.r, greaterThan(dark.tint.r));
  });

  for (final quality in GlassQuality.values) {
    testWidgets('LiquidGlass draws in ${quality.name}', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: LiquidGlass.capsule(
                  quality: quality,
                  padding: const EdgeInsets.all(12),
                  child: const Text('glass'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('glass'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The lens needs Impeller; in tests it falls back to blur until the
      // shader loads, so a backdrop filter is there for every see-through tier.
      expect(
        find.byType(BackdropFilter),
        quality.seesThrough ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('GlassPressable calls onTap and springs back', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: GlassPressable(
            onTap: () => taps++,
            child: const SizedBox(width: 80, height: 40),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(GlassPressable));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}
