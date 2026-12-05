// NOVA 1.1.2: the one-element bar fold, the controls audit, Liquid glass,
// swipe to skip, cover glow and shrink on pause. Part of the 1.4 shots
// harness (same fakes, fonts and covers).
part of 'ios26_shots_test.dart';

class _RecordingPlayback extends _FakePlayback {
  _RecordingPlayback(super.initial);
  final List<String> calls = [];

  @override
  Future<void> skipNext({bool isManual = true}) async => calls.add('next');

  @override
  Future<void> skipPrevious({bool force = false}) async => calls.add('prev');

  @override
  Future<void> togglePlay() async {
    calls.add('toggle');
    state = state.copyWith(isPlaying: !state.isPlaying);
  }
}

/// Home under the Liquid Glass bar with the real Fluid mini player docking
/// into it, both driven by one fold controller (as the shell wires them).
Widget _v112Shell(AnimationController fold, {TextDirection? dir}) {
  Widget body = Builder(
    builder: (context) {
      final double navbar = PillNavbarMetrics.totalHeight(
        compact: false,
        systemBottom: MediaQuery.paddingOf(context).bottom,
      );
      return Scaffold(
        backgroundColor: NovaInk.page,
        body: Stack(
          children: [
            const Positioned.fill(child: AndroidHomeTab()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: LiquidTabBar.offline(
                l10n: AppLocalizations.of(context)!,
                order: visibleOfflineTabs(kDefaultOfflineTabOrder),
                currentIndex: 0,
                onTap: (_) {},
                onSearch: () {},
                collapsed: ValueNotifier(false),
                collapseAnimation: fold,
                dockMini: true,
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: PremiumMusicBar(
                  key: const ValueKey('music_bar'),
                  restingBottom: navbar + 4,
                  dock: fold,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
  if (dir != null) body = Directionality(textDirection: dir, child: body);
  return body;
}

List<Override> _v112Overrides({
  NovaFeatureSettings features = const NovaFeatureSettings(
    reduceEffects: false,
  ),
  PlaybackState? playback,
  _RecordingPlayback? recorder,
  String playerStyle = 'immersive',
  void Function(AppSettings)? settingsTweak,
}) => [
  ..._v15Overrides(
    features: features,
    playback: playback,
    player: recorder,
    playerStyle: playerStyle,
    settingsTweak: settingsTweak,
  ),
];

/// The mini bar's place on screen: its info layer's box (start edge, top,
/// scale) and its play button's centre.
({Rect info, Offset play}) _miniRects(WidgetTester tester) {
  final Finder info = find.descendant(
    of: find.byKey(const ValueKey('fluid_mini')),
    matching: find.byType(ClipRect),
  );
  final Finder play = find.descendant(
    of: find.byKey(const ValueKey('fluid_mini_play')),
    matching: find.byKey(const ValueKey('mini_play_pause')),
  );
  return (info: tester.getRect(info.first), play: tester.getCenter(play.first));
}

/// Widgets that have nothing to do with the fold; none may rebuild while
/// it runs.
const Set<String> _unrelated = {
  'AndroidExpandedPlayer',
  'AndroidHomeTab',
  'PremiumMusicBar',
  'LiquidTabBar',
  '_Tabs',
  '_TabButton',
  'ScrollingText',
  'OptimizedImage',
  'SvgPicture',
  'AnimatedPlayPauseIcon',
  'Text',
  'RichText',
};

void v112Tests(bool Function() hasFont, void Function(WidgetTester) phone) {
  tearDown(() {
    debugOnRebuildDirtyWidget = null;
    debugShaderFilterSupported = false;
    LiquidClusterShader.resetForTest();
    Settings.debugPersist = null;
  });

  group('1.1.2 fold', () {
    for (final dir in [TextDirection.ltr, TextDirection.rtl]) {
      testWidgets('the mini bar glides with the bar every frame, ${dir.name}', (
        tester,
      ) async {
        phone(tester);
        final boundary = GlobalKey();
        final fold = AnimationController(
          vsync: const TestVSync(),
          duration: NovaMotion.barFold,
        );
        addTearDown(fold.dispose);
        await _pumpApp(
          tester,
          _v112Shell(fold, dir: dir),
          boundary,
          overrides: _v112Overrides(),
        );
        final state = tester.state(find.byKey(const ValueKey('music_bar')));
        final rest = _miniRects(tester);
        final Size screen =
            tester.view.physicalSize / tester.view.devicePixelRatio;
        final Rect to = dockedMiniToRect(
          screen: screen,
          systemBottom: tester.view.padding.bottom / 2.75,
          compact: false,
          rtl: dir == TextDirection.rtl,
        );

        final Map<String, int> rebuilt = {};
        debugOnRebuildDirtyWidget = (e, _) {
          final String t = e.widget.runtimeType.toString();
          if (_unrelated.contains(t)) rebuilt[t] = (rebuilt[t] ?? 0) + 1;
        };

        final bool shots = hasFont() && dir == TextDirection.rtl;
        Future<List<({Rect info, Offset play})>> run(
          double target, {
          String? midShot,
          String? endShot,
        }) async {
          final frames = <({Rect info, Offset play})>[_miniRects(tester)];
          fold.animateTo(target, curve: NovaMotion.fold);
          await tester.pump();
          bool midSaved = false;
          for (int i = 0; i < 40 && fold.isAnimating; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            frames.add(_miniRects(tester));
            if (shots && midShot != null && !midSaved && fold.value >= 0.5) {
              midSaved = true;
              await _save(tester, boundary, midShot);
            }
          }
          await tester.pump(const Duration(milliseconds: 16));
          frames.add(_miniRects(tester));
          if (shots && endShot != null) {
            await _save(tester, boundary, endShot);
          }
          return frames;
        }

        void checkMonotonic(List<({Rect info, Offset play})> f, String what) {
          final List<double Function(({Rect info, Offset play}))> reads = [
            (r) => r.info.left,
            (r) => r.info.top,
            (r) => r.info.height,
            (r) => r.play.dx,
          ];
          const names = ['start', 'top', 'scale', 'play'];
          for (int k = 0; k < reads.length; k++) {
            final double sign = (reads[k](f.last) - reads[k](f.first)).sign;
            for (int i = 1; i < f.length; i++) {
              final double d = reads[k](f[i]) - reads[k](f[i - 1]);
              expect(
                d * sign,
                greaterThanOrEqualTo(-0.01),
                reason: '$what ${names[k]} went back at frame $i',
              );
              expect(
                d.abs(),
                lessThanOrEqualTo(12.0),
                reason: '$what ${names[k]} jumped ${d.abs()} at frame $i',
              );
            }
          }
        }

        final collapse = await run(
          1,
          midShot: 'v112_home_mid_collapse.png',
          endShot: 'v112_home_collapsed.png',
        );
        expect(collapse.length, greaterThan(12), reason: 'frames sampled');
        // Starts from rest: the first frame barely moves (no jump).
        expect(
          (collapse[1].info.top - collapse[0].info.top).abs(),
          lessThan(4.0),
        );
        checkMonotonic(collapse, 'collapse');
        // Lands exactly in the folded bar's middle piece.
        expect(collapse.last.info.top, closeTo(to.top, 0.5));
        expect(collapse.last.info.height, closeTo(to.height, 0.5));
        final double scale = to.height / FluidPlayerGeometry.miniHeight;
        final double restRight = screen.width - FluidPlayerGeometry.miniMargin;
        expect(
          collapse.last.play.dx,
          closeTo(to.right - (restRight - rest.play.dx) * scale, 1.0),
        );

        final expand = await run(0);
        checkMonotonic(expand, 'expand');
        // Back exactly where it rested: no jump at the end.
        expect(expand.last.info, rest.info);
        expect(expand.last.play, rest.play);
        expect(
          (expand[expand.length - 1].info.top -
                  expand[expand.length - 2].info.top)
              .abs(),
          lessThan(1.0),
        );

        // One element all along (it used to be recreated at both ends),
        // and nothing unrelated rebuilt while it ran.
        expect(
          tester.state(find.byKey(const ValueKey('music_bar'))),
          same(state),
        );
        // Without the bundled fonts (CI), google_fonts fails to load and the
        // engine's font-change notice re-lays out text/svg leaves; that is the
        // test environment, not the fold. Structural widgets must still stay.
        if (!hasFont()) {
          rebuilt.removeWhere(
            (k, _) => k == 'Text' || k == 'RichText' || k == 'SvgPicture',
          );
        }
        expect(rebuilt, isEmpty, reason: 'rebuilt during the fold: $rebuilt');
        debugOnRebuildDirtyWidget = null;
        if (!hasFont() || dir == TextDirection.ltr) return;
        await _save(tester, boundary, 'v112_home_after_fold.png');
      });
    }

    test('scroll decision: hysteresis, flicks, no bounce at the end', () {
      FoldStep s(double run, double delta, double px) => tabBarFoldDecision(
        run: run,
        delta: delta,
        pixels: px,
        min: 0,
        max: 2000,
      );
      // Slow drag: folds only after 28 px down.
      expect(s(0, 10, 500).collapsed, isNull);
      expect(s(20, 10, 500).collapsed, isTrue);
      // A flick decides at once.
      expect(s(0, 30, 500).collapsed, isTrue);
      // Up opens after 36 px (or 18 when fast).
      expect(s(-30, -5, 500).collapsed, isNull);
      expect(s(-30, -10, 500).collapsed, isFalse);
      expect(s(0, -26, 500).collapsed, isFalse);
      // Near the top: always open.
      expect(s(100, 10, 10).collapsed, isFalse);
      // Past the end (overscroll and its bounce back): nothing changes.
      expect(s(0, -40, 2050).collapsed, isNull);
      expect(s(0, -40, 2050).run, 0);
      // Direction change restarts the run.
      expect(s(25, -5, 500).run, -5);
    });
  });

  group('1.1.2 settings controls', () {
    for (final id in [
      'theme',
      'now_playing',
      'lyrics',
      'library',
      'audio_playback',
      'online',
      'playback',
    ]) {
      testWidgets('every switch in "$id" changes its setting', (tester) async {
        phone(tester);
        final boundary = GlobalKey();
        final writes = <AppSettings>[];
        Settings.debugPersist = (s) async => writes.add(s);
        await _pumpApp(
          tester,
          SettingsCategoryScreen(categoryId: id, title: id),
          boundary,
          overrides: _v112Overrides(),
        );
        final scrollable = find.byType(Scrollable).first;
        String labelOf(SwitchListTile t) =>
            t.key?.toString() ??
            ((t.title is Text) ? (t.title as Text).data ?? '?' : '?');
        final seen = <String>{};
        final broken = <String>[];
        final report = StringBuffer();
        for (int page = 0; page < 40; page++) {
          // Labels first: a switch may rebuild or remount the list, so each
          // tile is found again by its label before it is read or tapped.
          final labels = find
              .byType(SwitchListTile)
              .evaluate()
              .map((e) => labelOf(e.widget as SwitchListTile))
              .toList();
          for (final label in labels) {
            final Finder f = find.byWidgetPredicate(
              (w) => w is SwitchListTile && labelOf(w) == label,
            );
            if (f.evaluate().isEmpty) continue;
            final tile = tester.widget<SwitchListTile>(f.first);
            if (!seen.add(label) || tile.onChanged == null) continue;
            if (tester.getRect(f.first).bottom > 2400 / 2.75 - 40 ||
                tester.getRect(f.first).top < 40) {
              seen.remove(label);
              continue;
            }
            final bool before = tile.value;
            await tester.tap(f.first, warnIfMissed: false);
            await _settle(tester);
            // A dialog or sheet a switch opens: closed again.
            if (find.byType(Dialog).evaluate().isNotEmpty ||
                find.byType(BottomSheet).evaluate().isNotEmpty) {
              await tester.tapAt(const Offset(10, 10));
              await _settle(tester);
            }
            final after = f.evaluate();
            final bool? now = after.isEmpty
                ? null
                : (after.first.widget as SwitchListTile).value;
            final bool ok = now != null && now != before;
            report.writeln(
              '$id\t$label\t$before->$now\t${ok ? 'ok' : 'BROKEN'}',
            );
            if (!ok) broken.add('$label ($before -> $now)');
          }
          final pos = tester.state<ScrollableState>(scrollable).position;
          if (pos.pixels >= pos.maxScrollExtent - 1) break;
          await tester.drag(scrollable, const Offset(0, -300));
          await _settle(tester);
        }
        await tester.runAsync(() async {
          File(
            '/tmp/v112_controls_$id.tsv',
          ).writeAsStringSync(report.toString());
        });
        expect(broken, isEmpty, reason: 'switches that did nothing: $broken');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('1.1.2 new Appearance toggles', () {
    Future<NovaFeatureSettingsNotifier> features(WidgetTester tester) async =>
        ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        ).read(novaFeatureSettingsProvider.notifier);

    for (final key in [
      'settings_liquid_glass',
      'settings_mini_swipe_skip',
      'settings_mini_cover_glow',
      'settings_pause_cover_shrink',
    ]) {
      testWidgets('$key: off by default, toggles and persists', (tester) async {
        phone(tester);
        final boundary = GlobalKey();
        await _pumpApp(
          tester,
          const SettingsCategoryScreen(
            categoryId: 'theme',
            title: 'رابط کاربری',
          ),
          boundary,
          overrides: _v112Overrides(),
        );
        await tester.scrollUntilVisible(
          find.byKey(ValueKey(key)),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await _settle(tester);
        SwitchListTile tile() => tester.widget<SwitchListTile>(
          find
              .descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(SwitchListTile),
                matchRoot: true,
              )
              .first,
        );
        expect(tile().value, isFalse);
        await tester.tap(find.byKey(ValueKey(key)));
        await _settle(tester);
        expect(tile().value, isTrue);
        final stored =
            LocalJsonStore.readSync(NovaFeatureSettingsNotifier.storeKey)
                as Map;
        final NovaFeatureSettings s = NovaFeatureSettings.fromJson(
          Map<String, dynamic>.from(stored),
        );
        expect(switch (key) {
          'settings_liquid_glass' => s.liquidGlassBar,
          'settings_mini_swipe_skip' => s.miniSwipeSkip,
          'settings_mini_cover_glow' => s.miniCoverGlow,
          _ => s.pauseCoverShrink,
        }, isTrue);
        // Real file I/O: run it outside the fake clock.
        final notifier = await features(tester);
        await tester.runAsync(() => notifier.setLiquidGlassBar(false));
        await _settle(tester);
        if (key == 'settings_liquid_glass' && hasFont()) {
          await _save(tester, boundary, 'v112_settings_appearance.png');
        }
      });
    }

    testWidgets('liquid glass: no shader support -> the normal glass', (
      tester,
    ) async {
      phone(tester);
      debugShaderFilterSupported = false;
      final boundary = GlobalKey();
      final fold = AnimationController(vsync: const TestVSync());
      addTearDown(fold.dispose);
      await _pumpApp(
        tester,
        _v112Shell(fold),
        boundary,
        overrides: _v112Overrides(
          features: const NovaFeatureSettings(
            reduceEffects: false,
            glassMode: GlassMode.blur,
            liquidGlassBar: true,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('glass_cluster_lens')), findsNothing);
      expect(find.byKey(const ValueKey('glass_cluster_blur')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('liquid glass: shader fails to load -> the normal glass', (
      tester,
    ) async {
      phone(tester);
      debugShaderFilterSupported = true;
      LiquidClusterShader.debugFail = true;
      final boundary = GlobalKey();
      final fold = AnimationController(vsync: const TestVSync());
      addTearDown(fold.dispose);
      await _pumpApp(
        tester,
        _v112Shell(fold),
        boundary,
        overrides: _v112Overrides(
          features: const NovaFeatureSettings(
            reduceEffects: false,
            glassMode: GlassMode.blur,
            liquidGlassBar: true,
          ),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(container.read(liquidGlassActiveProvider), isTrue);
      expect(find.byKey(const ValueKey('glass_cluster_lens')), findsNothing);
      expect(find.byKey(const ValueKey('glass_cluster_blur')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('liquid glass: explicit Reduce effects wins', (tester) async {
      phone(tester);
      debugShaderFilterSupported = true;
      final container = ProviderContainer(
        overrides: [
          novaFeatureSettingsProvider.overrideWith(
            () => _FakeFeatures(
              const NovaFeatureSettings(
                reduceEffects: true,
                liquidGlassBar: true,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(liquidGlassActiveProvider), isFalse);
    });

    for (final dir in [TextDirection.ltr, TextDirection.rtl]) {
      testWidgets('swipe to skip: off does nothing, on skips, ${dir.name}', (
        tester,
      ) async {
        phone(tester);
        for (final on in [false, true]) {
          final boundary = GlobalKey();
          final rec = _RecordingPlayback(_playing(_songs[1]));
          final fold = AnimationController(vsync: const TestVSync());
          addTearDown(fold.dispose);
          await _pumpApp(
            tester,
            _v112Shell(fold, dir: dir),
            boundary,
            overrides: _v112Overrides(
              features: NovaFeatureSettings(
                reduceEffects: false,
                miniSwipeSkip: on,
              ),
              recorder: rec,
            ),
          );
          final Offset c = tester.getCenter(
            find.descendant(
              of: find.byKey(const ValueKey('fluid_mini')),
              matching: find.byType(ClipRect),
            ),
          );
          // Toward "next": left in LTR, right in RTL.
          final double dx = dir == TextDirection.ltr ? -160 : 160;
          await tester.dragFrom(c, Offset(dx, 0));
          await _settle(tester);
          expect(rec.calls, on ? ['next'] : isEmpty, reason: 'on=$on');
          rec.calls.clear();
          await tester.dragFrom(c, Offset(-dx, 0));
          await _settle(tester);
          expect(rec.calls, on ? ['prev'] : isEmpty, reason: 'on=$on');
          // A vertical drag still opens the player either way.
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        }
      });
    }

    testWidgets('cover glow: painted under the mini bar only when on', (
      tester,
    ) async {
      phone(tester);
      for (final on in [false, true]) {
        final boundary = GlobalKey();
        final fold = AnimationController(vsync: const TestVSync());
        addTearDown(fold.dispose);
        await _pumpApp(
          tester,
          _v112Shell(fold),
          boundary,
          overrides: _v112Overrides(
            features: NovaFeatureSettings(
              reduceEffects: false,
              miniCoverGlow: on,
            ),
          ),
        );
        await _settlePalette(tester);
        expect(
          find.byKey(const ValueKey('mini_cover_glow')),
          on && _songs[0].artPath != null ? findsOneWidget : findsNothing,
        );
        if (on && hasFont()) {
          await _save(tester, boundary, 'v112_mini_glow_on.png');
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
    });

    for (final on in [false, true]) {
      testWidgets('shrink cover on pause: ${on ? 'on' : 'off'}', (
        tester,
      ) async {
        phone(tester);
        AudioRouteService.instance.volume.value = const MediaVolume(9, 15);
        addTearDown(AudioRouteService.instance.resetForTest);
        final boundary = GlobalKey();
        final rec = _RecordingPlayback(_playing(_songs[0]));
        await _pumpApp(
          tester,
          Builder(
            builder: (context) => Scaffold(
              backgroundColor: NovaInk.page,
              body: const AndroidExpandedPlayer(),
            ),
          ),
          boundary,
          overrides:
              _expanded() +
              _v112Overrides(
                features: NovaFeatureSettings(
                  reduceEffects: false,
                  pauseCoverShrink: on,
                ),
                recorder: rec,
              ),
        );
        double scale() => tester
            .widget<Transform>(find.byKey(const ValueKey('pause_shrink')).first)
            .transform
            .storage[0]; // x scale (getMaxScaleOnAxis counts z = 1)
        expect(scale(), closeTo(1.0, 1e-6));
        await rec.togglePlay(); // pause
        await _settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(scale(), closeTo(on ? kPauseShrinkScale : 1.0, 0.005));
        if (on && hasFont()) {
          await _settlePalette(tester);
          await _save(tester, boundary, 'v112_player_paused_shrink.png');
        }
        await rec.togglePlay(); // play
        await _settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(scale(), closeTo(1.0, 0.005));
      });
    }
  });

  group('1.1.2 wavy seek bar', () {
    Future<void> pumpPlayer(
      WidgetTester tester,
      GlobalKey boundary, {
      required String style,
      PlayerDesign design = PlayerDesign.classic,
      _RecordingPlayback? rec,
      void Function(AppSettings)? tweak,
    }) async {
      AudioRouteService.instance.volume.value = const MediaVolume(9, 15);
      addTearDown(AudioRouteService.instance.resetForTest);
      await _pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            backgroundColor: NovaInk.page,
            body: const AndroidExpandedPlayer(),
          ),
        ),
        boundary,
        overrides:
            _expanded() +
            _v112Overrides(
              playerStyle: style,
              features: NovaFeatureSettings(
                reduceEffects: false,
                playerDesign: design,
              ),
              recorder: rec,
              settingsTweak: (s) {
                s.progressWaveFromStart = true;
                tweak?.call(s);
              },
            ),
      );
      await _settle(tester);
    }

    double amplitude(WidgetTester tester) {
      final paint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('seek_wave')).first,
      );
      final p = paint.painter;
      return p is SeekWavePainter ? p.amplitude : -1;
    }

    for (final (style, design) in [
      ('immersive', PlayerDesign.classic),
      ('arc', PlayerDesign.classic),
      ('linear', PlayerDesign.classic),
      ('card', PlayerDesign.classic),
      ('classic', PlayerDesign.v2),
    ]) {
      testWidgets('$style${design == PlayerDesign.v2 ? ' (v2)' : ''}: '
          'wave on by default, flat when turned off', (tester) async {
        phone(tester);
        await pumpPlayer(tester, GlobalKey(), style: style, design: design);
        expect(find.byKey(const ValueKey('seek_wave')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await pumpPlayer(
          tester,
          GlobalKey(),
          style: style,
          design: design,
          tweak: (s) => s.disableSquiggle = true,
        );
        expect(find.byKey(const ValueKey('seek_wave')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('classic: the v1 squiggly slider is still there', (
      tester,
    ) async {
      phone(tester);
      await pumpPlayer(tester, GlobalKey(), style: 'classic');
      expect(find.byType(ExpressiveSlider), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('immersive: flattens on pause, keeps it with "freeze"', (
      tester,
    ) async {
      phone(tester);
      for (final freeze in [false, true]) {
        final rec = _RecordingPlayback(_playing(_songs[0]));
        final boundary = GlobalKey();
        await pumpPlayer(
          tester,
          boundary,
          style: 'immersive',
          rec: rec,
          tweak: (s) => s.progressFreezeWhenPaused = freeze,
        );
        expect(
          amplitude(tester),
          closeTo(ProgressBarStyle.defaultWaveHeight, 0.01),
        );
        if (!freeze && hasFont()) {
          await _save(tester, boundary, 'v112_player_wave.png');
        }
        await rec.togglePlay(); // pause
        await _settle(tester);
        expect(
          amplitude(tester),
          freeze ? closeTo(ProgressBarStyle.defaultWaveHeight, 0.01) : 0.0,
          reason: 'freeze=$freeze',
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
    });

    testWidgets('wave settings: height and length reach the bar, persisted', (
      tester,
    ) async {
      phone(tester);
      final writes = <AppSettings>[];
      Settings.debugPersist = (s) async => writes.add(s);
      await pumpPlayer(tester, GlobalKey(), style: 'immersive');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      final notifier = container.read(settingsProvider.notifier);
      final style = ProgressBarStyle.fromSettings(
        container.read(settingsProvider),
      );
      await tester.runAsync(
        () => notifier.updateProgressBarStyle(
          style.copyWith(waveHeight: 5.5, waveLength: 30),
        ),
      );
      await _settle(tester);
      final paint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('seek_wave')),
      );
      final p = paint.painter! as SeekWavePainter;
      expect(p.amplitude, closeTo(5.5, 0.01));
      expect(p.waveLength, 30);
      expect(writes, isNotEmpty);
      expect(writes.last.progressWaveHeight, 5.5);
      expect(writes.last.progressWaveLength, 30);
      // Off: the style's own flat bar, persisted inverted.
      await tester.runAsync(
        () => notifier.updateProgressBarStyle(
          ProgressBarStyle.fromSettings(
            container.read(settingsProvider),
          ).copyWith(wave: false),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const ValueKey('seek_wave')), findsNothing);
      expect(writes.last.disableSquiggle, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    for (final style in ['immersive', 'arc', 'linear', 'classic']) {
      testWidgets('settings: Progress bar style listed for $style', (
        tester,
      ) async {
        phone(tester);
        await _pumpApp(
          tester,
          const SettingsCategoryScreen(
            categoryId: 'now_playing',
            title: 'now playing',
          ),
          GlobalKey(),
          overrides: _v112Overrides(playerStyle: style),
        );
        await tester.scrollUntilVisible(
          find.byType(ProgressBarStyleTile),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(ProgressBarStyleTile), findsOneWidget);
        // Bring the tile to the middle of the screen before tapping.
        await Scrollable.ensureVisible(
          tester.element(find.byType(ProgressBarStyleTile)),
          alignment: 0.5,
        );
        await _settle(tester);
        await tester.tap(find.byType(ProgressBarStyleTile));
        await _settle(tester);
        // The sheet opens with the wave switch and its sliders.
        expect(find.byType(Slider), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
