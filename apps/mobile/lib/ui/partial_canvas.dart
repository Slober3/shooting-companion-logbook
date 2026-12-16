part of 'partial_alignment.dart';

Offset _offset(NormalizedPoint p, Size s) => Offset(p.x * s.width, p.y * s.height);

int _nearest(List<NormalizedPoint> points, Offset at, Size rendered) {
  double distance(int i) => (at - _offset(points[i], rendered)).distance;
  int hit = 0;
  for (int i = 1; i < points.length; i++) {
    if (distance(i) < distance(hit)) hit = i;
  }
  return hit;
}

extension on _PartialAlignmentState {
  int? pick(Offset at, Size display, double zoom) {
    if (!showLines || points.isEmpty) return null;
    final i = _nearest(points, at, display);
    if ((_offset(points[i], display) - at).distance * zoom <= 24) return i;
    if (!perspective && points.length >= 2) {
      final c = _offset(points.first, display);
      final radius = (_offset(points[1], display) - c).distance;
      if (((at - c).distance - radius).abs() * zoom <= 12) return -1;
    }
    return null;
  }

  Widget photoCanvas(Size original, Size display, Json? anchor) => SizedBox.fromSize(
    size: display,
    child: ValueListenableBuilder<Matrix4>(
      valueListenable: view,
      builder: (context, matrix, child) {
        final zoom = matrix.storage[0];
        return Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              transformationController: view,
              maxScale: 12,
              child: RawGestureDetector(
                key: const ValueKey('partial-photo'),
                behavior: HitTestBehavior.opaque,
                gestures: {
                  PointGesture<int>: GestureRecognizerFactoryWithHandlers<PointGesture<int>>(
                    PointGesture<int>.new,
                    (r) {
                      r.pick = (at) => pick(at, display, zoom);
                      r.tap = (at) => place(at, display);
                      r.preview = (i, at) => move(i, at, display);
                      r.finish = finish;
                    },
                  ),
                },
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      child!,
                      if (anchor != null && showLines)
                        CustomPaint(
                          painter: Diagram(
                            Work(w.spec, photo: w.photo, turns: w.turns, anchor: anchor),
                            scale: zoom,
                          ),
                        ),
                      if (showLines)
                        CustomPaint(
                          painter: _Guide(List.of(points), anchor != null, perspective, zoom),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (drag != null) PointLoupe(MatrixUtils.transformPoint(matrix, drag!), display),
          ],
        );
      },
      child: Image.file(
        widget.photo,
        fit: BoxFit.fill,
        cacheWidth: math.min(original.width.toInt(), 1800),
      ),
    ),
  );
}

class _Guide extends CustomPainter {
  _Guide(this.points, this.ready, this.perspective, this.zoom);
  final List<NormalizedPoint> points;
  final bool ready, perspective;
  final double zoom;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final pts = [for (final p in points) _offset(p, size)];
    final paint = Paint()..style = PaintingStyle.stroke;
    void circle(Offset center, double radius, Color color, {double stroke = 2.5}) {
      canvas.drawCircle(
        center,
        radius,
        paint
          ..color = ink
          ..strokeWidth = (stroke + 2) / zoom,
      );
      canvas.drawCircle(
        center,
        radius,
        paint
          ..color = color
          ..strokeWidth = stroke / zoom,
      );
    }

    if (pts.length > 1) {
      final r = pts[1] - pts[0];
      if (perspective) {
        for (final p in pts.skip(1)) {
          canvas.drawLine(
            pts.first,
            p,
            paint
              ..color = mint
              ..strokeWidth = 1 / zoom,
          );
        }
      } else if (!ready) {
        circle(pts.first, r.distance, mint, stroke: 1.5);
        if (pts.length == 2) {
          final quarter = Offset(-r.dy, r.dx);
          for (final target in [pts.first + quarter, pts.first - quarter]) {
            circle(target, 10 / zoom, ochre);
          }
        }
      }
    }
    for (final (i, p) in pts.indexed) {
      circle(p, 8 / zoom, i == 0 ? mint : ochre);
      circle(p, 1 / zoom, Colors.white, stroke: 1);
    }
  }

  @override
  bool shouldRepaint(_Guide oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.ready != ready ||
      oldDelegate.perspective != perspective ||
      oldDelegate.zoom != zoom;
}
