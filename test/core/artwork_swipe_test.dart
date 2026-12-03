import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/core/gestures/artwork_swipe.dart';

void main() {
  Future<(List<String>, List<String>)> pump(WidgetTester tester) async {
    final swipe = <String>[];
    final pan = <String>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GestureDetector(
          onPanUpdate: (_) => pan.add('update'),
          child: Center(
            child: GestureDetector(
              onTap: () {},
              onDoubleTap: () {},
              child: ArtworkSwipe(
                onUpdate: (_) => swipe.add('update'),
                onEnd: (_) => swipe.add('end'),
                child: const SizedBox.square(
                  key: ValueKey('art'),
                  dimension: 300,
                  child: ColoredBox(color: Color(0xFF000000)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return (swipe, pan);
  }

  testWidgets('a sideways swipe on the cover stays with the cover', (
    tester,
  ) async {
    final (swipe, pan) = await pump(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('art'))),
    );
    await g.moveBy(const Offset(30, 4));
    await g.moveBy(const Offset(60, 6));
    await g.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(swipe, contains('end'));
    expect(pan, isEmpty);
  });

  testWidgets('a pull down from the cover goes to the sheet at once', (
    tester,
  ) async {
    final (swipe, pan) = await pump(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('art'))),
    );
    await g.moveBy(const Offset(8, 20));
    await g.moveBy(const Offset(4, 40));
    await g.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(swipe, isEmpty);
    expect(pan, isNotEmpty);
  });
}
