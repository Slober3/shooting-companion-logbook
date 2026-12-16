part of '../board.dart';

/// Own taps and one-finger drags on a point only. Pass empty-space drags to
/// the parent scroller (or the zoomed image) and two fingers to InteractiveViewer.
/// Local positions already incorporate the transformation of the image.
class PointGesture<T extends Object> extends OneSequenceGestureRecognizer {
  late T? Function(Offset) pick;
  late void Function(Offset) tap;
  late void Function(T, Offset) preview;
  late void Function(bool) finish;

  int? _pointer;
  late Offset _start;
  T? _candidate;
  bool _dragging = false;

  @override
  String get debugDescription => 'punt op de kaart';

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) {
      // The gesture changed into a pinch, including when started on a point.
      _stop();
      return;
    }
    _pointer = event.pointer;
    _start = event.position;
    _candidate = pick(event.localPosition);
    super.addAllowedPointer(event);
  }

  void _stop({bool commit = false}) {
    final id = _pointer;
    if (id == null) return;
    final dragged = _dragging;
    _pointer = null;
    _candidate = null;
    _dragging = false;
    stopTrackingPointer(id);
    resolvePointer(id, GestureDisposition.rejected);
    if (dragged) finish(commit);
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _pointer) _stop();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  void handleEvent(PointerEvent event) {
    if (_pointer != event.pointer) return;
    if (event is PointerCancelEvent) {
      _stop();
    } else if (event is PointerMoveEvent) {
      final hit = _candidate;
      if (!_dragging && (event.position - _start).distance < (hit == null ? 10 : 5)) return;
      if (hit == null) {
        _stop();
        return;
      }
      resolvePointer(event.pointer, GestureDisposition.accepted);
      if (_pointer == null) return;
      _dragging = true;
      preview(hit, event.localPosition);
    } else if (event is PointerUpEvent) {
      resolvePointer(event.pointer, GestureDisposition.accepted);
      if (_pointer == null) return;
      if (_dragging) {
        _stop(commit: true);
      } else {
        _stop();
        tap(event.localPosition);
      }
    }
  }
}

class PointLoupe extends StatelessWidget {
  const PointLoupe(this.at, this.size, {super.key});
  final Offset at;
  final Size size;

  @override
  Widget build(BuildContext context) {
    const radius = 39.0;
    if (size.shortestSide < 2 * radius + 6) return const SizedBox.shrink();
    final center = Offset(
      at.dx.clamp(radius + 3, size.width - radius - 3).toDouble(),
      at.dy >= 102 ? at.dy - 60 : math.min(at.dy + 68, size.height - radius - 3),
    );
    return Positioned(
      left: center.dx - radius,
      top: center.dy - radius,
      child: IgnorePointer(
        child: RawMagnifier(
          decoration: const MagnifierDecoration(
            shape: CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
            shadows: [BoxShadow(blurStyle: BlurStyle.outer, blurRadius: 8, color: Colors.black45)],
          ),
          magnificationScale: 2.2,
          focalPointOffset: at - center,
          size: const Size.square(radius * 2),
          child: const Center(
            child: DecoratedBox(
              decoration: BoxDecoration(color: ochre, shape: BoxShape.circle),
              child: SizedBox.square(dimension: 5),
            ),
          ),
        ),
      ),
    );
  }
}
