import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/player/presentation/widgets/lyrics_offset_sheet.dart';
import 'package:nova_player/features/player/presentation/widgets/sleep_timer_sheet.dart';
import 'package:nova_player/features/settings/presentation/widgets/nav_customizer_sheet.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

Widget _wrapWithL10n(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  group('NavCustomizerSheet', () {
    testWidgets('toggles switches, adjusts sliders, and reorders tabs', (
      tester,
    ) async {
      NavAppearance? latest;

      await tester.pumpWidget(
        _wrapWithL10n(
          NavCustomizerSheet(
            value: const NavAppearance(),
            onChanged: (v) => latest = v,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_glass_switch')));
      await tester.pump();
      expect(latest?.glassEnabled, isTrue);

      await tester.tap(find.byKey(const Key('nav_labels_switch')));
      await tester.pump();
      expect(latest?.showLabels, isFalse);

      await tester.drag(
        find.byKey(const Key('nav_blur_slider')),
        const Offset(120, 0),
      );
      await tester.pump();
      expect(latest!.blurSigma, greaterThan(14.0));

      await tester.drag(
        find.byKey(const Key('nav_tint_slider')),
        const Offset(100, 0),
      );
      await tester.pump();
      expect(latest!.tintOpacity, greaterThan(0.55));

      await tester.drag(
        find.byKey(const Key('nav_radius_slider')),
        const Offset(-100, 0),
      );
      await tester.pump();
      expect(latest!.cornerRadius, lessThan(28.0));

      final reorderList = tester.widget<ReorderableListView>(
        find.byKey(const Key('nav_tab_reorder_list')),
      );
      // Client is gated off in 1.1.0: three tabs shown, Home moved to the
      // end of them, the hidden Client keeps its stored slot after them.
      reorderList.onReorder!(0, 3);
      await tester.pump();
      expect(
        latest!.offlineTabOrder,
        equals([
          OfflineTab.replay,
          OfflineTab.library,
          OfflineTab.home,
          OfflineTab.client,
        ]),
      );
      expect(latest!.offlineTabOrder, contains(OfflineTab.client));
    });
  });

  group('SleepTimerSheet', () {
    testWidgets('handles presets, end of track, custom duration, and cancel', (
      tester,
    ) async {
      Duration? selectedDuration;
      var endOfTrackTapped = false;
      var cancelTapped = false;

      await tester.pumpWidget(
        _wrapWithL10n(
          SleepTimerSheet(
            isActive: true,
            onSelectDuration: (d) => selectedDuration = d,
            onSelectEndOfTrack: () => endOfTrackTapped = true,
            onCancel: () => cancelTapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sleep_preset_15')));
      await tester.pump();
      expect(selectedDuration, const Duration(minutes: 15));

      await tester.tap(find.byKey(const Key('sleep_end_of_track')));
      await tester.pump();
      expect(endOfTrackTapped, isTrue);

      await tester.tap(find.byKey(const Key('sleep_custom_toggle')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sleep_custom_confirm')));
      await tester.pump();
      expect(selectedDuration, const Duration(minutes: 25));

      await tester.tap(find.byKey(const Key('sleep_cancel_button')));
      await tester.pump();
      expect(cancelTapped, isTrue);
    });
  });

  group('LyricsOffsetSheet', () {
    testWidgets('steps by 0.1s and resets to 0.0 in RTL locale', (
      tester,
    ) async {
      double? latestOffset;

      await tester.pumpWidget(
        _wrapWithL10n(
          LyricsOffsetSheet(
            initialOffsetSeconds: 0.4,
            onChanged: (v) => latestOffset = v,
          ),
          locale: const Locale('fa'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('lyrics_offset_increment')));
      await tester.pump();
      expect(latestOffset, 0.5);

      await tester.tap(find.byKey(const Key('lyrics_offset_decrement')));
      await tester.pump();
      expect(latestOffset, 0.4);

      await tester.tap(find.byKey(const Key('lyrics_offset_reset')));
      await tester.pump();
      expect(latestOffset, 0.0);
    });
  });
}
