import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/features/client/presentation/spotify_connect_screen.dart';
import 'package:nova_player/features/settings/domain/app_defaults.dart';
import 'package:nova_player/l10n/app_localizations.dart';

/// Renders the Connect Spotify screen in the app's own dark theme and fonts
/// at phone size (1080x2340 @3x) and writes PNG screenshots.
///
/// Set NOVA_SHOT_DIR to choose where they go; without it nothing is written
/// and only the layout checks run.
const _shotDirEnv = 'NOVA_SHOT_DIR';

/// No bundled font covers Persian; on a phone the OS supplies it. These
/// stand in for the system font when present.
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
  await _loadFamily('Stack Sans Text', _dir('assets/fonts/stack_sans_text'));
  await _loadFamily(
    'Noto Sans Devanagari',
    _dir('assets/fonts/noto_sans_devanagari'),
  );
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

/// The MaterialApp theme main.dart builds with default settings (dark,
/// pure black, default accent, Stack Sans Text app font).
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

Widget _app(Locale locale, Widget screen, GlobalKey boundary) {
  return RepaintBoundary(
    key: boundary,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _appTheme(),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: screen,
    ),
  );
}

Future<void> _shoot(
  WidgetTester tester, {
  required Locale locale,
  required Widget screen,
  required String file,
}) async {
  final boundary = GlobalKey();
  await tester.pumpWidget(_app(locale, screen, boundary));
  // SVG assets decode asynchronously.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull);

  final dir = Platform.environment[_shotDirEnv];
  if (dir == null) return;
  await tester.runAsync(() async {
    final ro =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await ro.toImage(pixelRatio: 3);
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
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 72, bottom: 48);
    addTearDown(tester.view.reset);
  }

  testWidgets('sign-in screen, Persian', (tester) async {
    phone(tester);
    await _shoot(
      tester,
      locale: const Locale('fa'),
      screen: SpotifyConnectScreen(
        onBack: () {},
        onLater: () {},
        onOpenDeveloperSite: () {},
        onSignIn: (_) {},
        initialClientId: '3f9c2a7be61d4c08a5e0b7d14c92f6aa',
      ),
      file: 'real_spotify_connect_fa.png',
    );
    expect(find.text('اتصال اسپاتیفای'), findsOneWidget);
    expect(find.text(kSpotifyRedirectUri), findsOneWidget);
    // Screenshot only: CI has no Vazirmatn in /tmp, so nothing to draw.
    if (!hasPersianFont) return;
  });

  testWidgets('sign-in screen, English; Sign in passes the Client ID', (
    tester,
  ) async {
    phone(tester);
    String? signedInWith;
    var later = 0;
    await _shoot(
      tester,
      locale: const Locale('en'),
      screen: SpotifyConnectScreen(
        onBack: () {},
        onLater: () => later++,
        onOpenDeveloperSite: () {},
        onSignIn: (id) => signedInWith = id,
      ),
      file: 'real_spotify_connect_en.png',
    );

    // Disabled until a Client ID is entered.
    await tester.tap(find.byKey(const Key('spotify_sign_in_button')));
    await tester.pump();
    expect(signedInWith, isNull);

    await tester.enterText(
      find.byKey(const Key('spotify_client_id_field')),
      '  abc123  ',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('spotify_sign_in_button')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(signedInWith, 'abc123');

    await tester.tap(find.byKey(const Key('spotify_later_button')));
    await tester.pump();
    expect(later, 1);
  });

  testWidgets('connected state, Persian', (tester) async {
    phone(tester);
    var disconnected = false;
    await _shoot(
      tester,
      locale: const Locale('fa'),
      screen: SpotifyConnectScreen(
        onBack: () {},
        onSignIn: (_) {},
        onDisconnect: () => disconnected = true,
        connectedName: 'علی رضایی',
      ),
      file: 'real_spotify_connected_fa.png',
    );
    expect(find.text('متصل'), findsOneWidget);
    await tester.tap(find.byKey(const Key('spotify_disconnect_button')));
    await tester.pump();
    expect(disconnected, isTrue);
  });
}
