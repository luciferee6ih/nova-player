import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A horizontal drag that steps aside as soon as the finger moves mostly
/// down (or up): the open player's sheet drag then wins the arena on the
/// spot instead of waiting for the pan slop, so a pull that starts on the
/// cover takes the whole sheet down with it. Sideways swipes (skip) work as
/// before.
class ArtworkSwipeRecognizer extends HorizontalDragGestureRecognizer {
  ArtworkSwipeRecognizer({super.debugOwner});

  final Map<int, Offset> _down = <int, Offset>{};
  bool _accepted = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _down[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void acceptGesture(int pointer) {
    _accepted = true;
    super.acceptGesture(pointer);
  }

  @override
  void rejectGesture(int pointer) {
    _down.remove(pointer);
    super.rejectGesture(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    final Offset? start = _down[event.pointer];
    if (!_accepted && start != null && event is PointerMoveEvent) {
      final Offset d = event.position - start;
      final double slop = computeHitSlop(event.kind, gestureSettings);
      if (d.dy.abs() > slop && d.dy.abs() > d.dx.abs()) {
        _down.remove(event.pointer);
        resolvePointer(event.pointer, GestureDisposition.rejected);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _accepted = false;
    _down.clear();
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  String get debugDescription => 'artwork swipe';
}

/// [child] with a sideways swipe that yields vertical drags to the player
/// sheet (see [ArtworkSwipeRecognizer]).
class ArtworkSwipe extends StatelessWidget {
  const ArtworkSwipe({
    super.key,
    required this.child,
    this.onStart,
    this.onUpdate,
    this.onEnd,
    this.onCancel,
  });

  final Widget child;
  final GestureDragStartCallback? onStart;
  final GestureDragUpdateCallback? onUpdate;
  final GestureDragEndCallback? onEnd;
  final GestureDragCancelCallback? onCancel;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: <Type, GestureRecognizerFactory>{
      ArtworkSwipeRecognizer:
          GestureRecognizerFactoryWithHandlers<ArtworkSwipeRecognizer>(
            () => ArtworkSwipeRecognizer(debugOwner: this),
            (r) => r
              ..onStart = onStart
              ..onUpdate = onUpdate
              ..onEnd = onEnd
              ..onCancel = onCancel,
          ),
    },
    child: child,
  );
}
