import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String?>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments as String?);
          }
          return null;
        });
  });
  tearDown(() {
    AppHaptics.enabled = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('play/pause, tab switch and player release are light taps', () async {
    AppHaptics.enabled = true;
    AppHaptics.playPause();
    AppHaptics.tabSwitch();
    AppHaptics.playerRelease();
    await Future<void>.delayed(Duration.zero);
    expect(calls, List.filled(3, 'HapticFeedbackType.lightImpact'));
  });

  test('the Haptic feedback setting (off) silences them', () async {
    AppHaptics.enabled = false;
    AppHaptics.playPause();
    AppHaptics.tabSwitch();
    AppHaptics.playerRelease();
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
  });
}
