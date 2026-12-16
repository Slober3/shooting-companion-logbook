part of '../board.dart';

class Coordinates {
  Coordinates(this.work, this.size)
    : matrix = work.anchor == null || work.spec.rule.target == null
          ? null
          : g.ProjectiveTransform(List<double>.from(work.anchor!['matrix']));
  final Work work;
  final Size size;
  domain.TargetProfile get target => work.spec.rule.target!;
  bool get photoOnly => work.photo != null && matrix == null;
  final g.ProjectiveTransform? matrix;
  late final inverse = matrix?.inverse();
  Offset position(Mark mark) => photoOnly
      ? Offset((mark.sourceX ?? -1) * size.width, (mark.sourceY ?? -1) * size.height)
      : image(mark.x, mark.y);
  Offset image(double x, double y) {
    final p = inverse?.apply(g.TransformPoint(x, y));
    return Offset(
      (p?.x ?? (x / target.physicalCardWidthMm + .5)) * size.width,
      (p?.y ?? (y / target.physicalCardHeightMm + .5)) * size.height,
    );
  }

  Offset physical(Offset position) {
    final u = position.dx / size.width, v = position.dy / size.height;
    final p = matrix?.apply(g.TransformPoint(u, v));
    return p == null
        ? Offset((u - .5) * target.physicalCardWidthMm, (v - .5) * target.physicalCardHeightMm)
        : Offset(p.x, p.y);
  }

  bool place(Mark m, Offset position) {
    if (size.isEmpty ||
        !position.isFinite ||
        position.dx < 0 ||
        position.dy < 0 ||
        position.dx > size.width ||
        position.dy > size.height) {
      return false;
    }
    if (photoOnly) {
      // Only normalized image coordinates exist until the photo is aligned.
      m
        ..sourceX = position.dx / size.width
        ..sourceY = position.dy / size.height
        ..x = 0
        ..y = 0
        ..bull = null
        ..choice = Choice.checked;
      return true;
    }
    final Offset point;
    try {
      point = physical(position);
    } on StateError {
      // A projective horizon in the margin is not a valid place on the card.
      return false;
    }
    if (!point.isFinite ||
        point.dx.abs() > target.physicalCardWidthMm / 2 ||
        point.dy.abs() > target.physicalCardHeightMm / 2) {
      return false;
    }
    final bull = target.bullAt(point.dx, point.dy, recordOnly: true);
    if (work.spec.rule.isBr && bull == null) return false;
    m.x = point.dx;
    m.y = point.dy;
    m.bull = bull?.id;
    m.choice = Choice.checked;
    if (work.photo != null) {
      m.sourceX = position.dx / size.width;
      m.sourceY = position.dy / size.height;
    }
    return true;
  }
}

enum _DotSize {
  small('S', 6.5),
  medium('M', 9),
  large('L', 13);

  const _DotSize(this.key, this.radius);
  final String key;
  final double radius;
  static _DotSize read(Object? key) => values.where((s) => s.key == key).firstOrNull ?? medium;
}

/// Calibration, drawing and touch placement share the same transform.
/// Visual magnification and badge size must never change stored positions.
class Diagram extends CustomPainter {
  Diagram(
    this.work, {
    this.lines = true,
    this.markers = true,
    this.selected,
    this.scale = 1,
    this.radius = 9,
    this.moving,
    this.outerValue,
    this.transform,
  });
  final Work work;
  final bool lines, markers;
  final String? selected;
  final double scale, radius;
  final Offset? moving;
  final int? outerValue;
  final Matrix4? transform;

  void text(Canvas canvas, String value, Offset at, Color color, double size) {
    final label = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, at - Offset(label.width / 2, label.height / 2));
    label.dispose();
  }

  void _rings(Canvas canvas, Coordinates coord) {
    final target = coord.target, size = coord.size;
    final blank = work.photo == null;
    final paint = Paint();
    if (blank) canvas.drawRect(Offset.zero & size, paint..color = const Color(0xfffbf7e9));
    // Draw the geometry once in card coordinates. Flutter transforms the
    // circles, including the perspective of non-parallel paper edges.
    final m = coord.inverse?.matrix;
    final sx = size.width, sy = size.height;
    final matrix = m == null
        ? (Matrix4.identity()
            ..translateByDouble(sx / 2, sy / 2, 0, 1)
            ..scaleByDouble(
              sx / target.physicalCardWidthMm,
              sy / target.physicalCardHeightMm,
              1,
              1,
            ))
        : Matrix4(
            sx * m[0],
            sy * m[3],
            0,
            m[6],
            sx * m[1],
            sy * m[4],
            0,
            m[7],
            0,
            0,
            1,
            0,
            sx * m[2],
            sy * m[5],
            0,
            m[8],
          );
    canvas.save();
    canvas.transform(matrix.storage);
    final px = 1 / (coord.image(1, 0) - coord.image(0, 0)).distance / scale;
    final centers = target.bulls.isEmpty
        ? [(0.0, 0.0, '')]
        : [
            for (final b in target.bulls)
              (b.centerXMm, b.centerYMm, b.role == domain.TargetBullRole.sighter ? 'P' : b.label),
          ];
    for (final (x, y, label) in centers) {
      final center = Offset(x, y);
      final black = target.blackOuterDiameterMm ?? 0;
      if (blank && black > 0) {
        canvas.drawCircle(
          center,
          black / 2,
          paint
            ..color = const Color(0xff253331)
            ..style = PaintingStyle.fill,
        );
      }
      final rings = Path();
      for (final ring in target.rings) {
        if (outerValue != null && ring.value < outerValue!) continue;
        final radius = ring.outerDiameterMm / 2;
        if (!blank) {
          rings.addOval(Rect.fromCircle(center: center, radius: radius));
          continue;
        }
        final color = radius * 2 <= black ? Colors.white70 : Colors.blueGrey;
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = .85 * px
          ..color = color;
        canvas.drawCircle(center, radius, paint);
        if (label.isEmpty && ring.value < 10) {
          // Keep the text clear of the line and large enough when zoomed.
          final font = math.min(13 * px, 16.0);
          text(canvas, ring.value.toString(), Offset(x + radius - 12, y), color, font);
        }
      }
      final inner = target.innerTenDiameterMm;
      if (inner != null && inner / px >= 2.5) {
        if (blank) {
          canvas.drawCircle(
            center,
            inner / 2,
            paint..color = black > 0 ? Colors.white70 : Colors.blueGrey,
          );
        } else {
          rings.addOval(Rect.fromCircle(center: center, radius: inner / 2));
        }
      }
      if (!blank) {
        // A dark edge and a bright line stay visible on both paper and ink.
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * px
          ..color = const Color(0x60032f30);
        canvas.drawPath(rings, paint);
        canvas.drawPath(
          rings,
          paint
            ..strokeWidth = 1.05 * px
            ..color = const Color(0xd34dfbda),
        );
      }
      if (label.isNotEmpty) {
        text(
          canvas,
          label,
          Offset(x - 19, y - 20),
          label == 'P' ? Colors.blueGrey : petrol,
          math.min(11 * px, 8.5),
        );
      }
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final coord = Coordinates(work, size);
    if (transform != null) canvas.transform(transform!.storage);
    // Clip only at the viewing window. Zooming out on a cropped picture
    // reveals the continuing ring arcs beyond the paper's visible portion.
    if (!coord.photoOnly && (lines || work.photo == null)) _rings(canvas, coord);
    canvas.clipRect(Offset.zero & size);
    if (markers) {
      int? last;
      for (final (i, m) in work.marks.indexed) {
        if (m.miss || m.choice == Choice.excluded) continue;
        if (m.id == selected) {
          last = i;
        } else {
          _mark(canvas, coord, m, i, false);
        }
      }
      if (last != null) _mark(canvas, coord, work.marks[last], last, true);
    }
    canvas.restore();
  }

  void _mark(Canvas canvas, Coordinates coord, Mark m, int i, bool active) {
    final point = (active ? moving : null) ?? coord.position(m);
    final paint = Paint();
    final color = switch (m.choice) {
      Choice.pending => ochre,
      Choice.proposed => const Color(0xffb3deff),
      _ => mint,
    };
    final r = radius / scale;
    if (active && moving != null) {
      // An open centre keeps the underlying photo visible behind the loupe.
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / scale
        ..color = ink;
      canvas.drawCircle(point, r, paint);
      canvas.drawCircle(
        point,
        r,
        paint
          ..strokeWidth = 1.5 / scale
          ..color = mint,
      );
      return;
    }
    if (active) {
      canvas.drawCircle(point, r + 4.5 / scale, paint..color = ink);
      canvas.drawCircle(point, r + 3.5 / scale, paint..color = Colors.white);
    }
    canvas.drawCircle(point, r + 1.6 / scale, paint..color = ink);
    canvas.drawCircle(point, r, paint..color = color);
    final label = m.choice == Choice.pending
        ? (m.reason == 'Scoregrens' ? '◇' : '?')
        : m.count > 1
        ? '${m.count}×'
        : coord.photoOnly
        ? '${i + 1}'
        : m.badge(work.spec.rule, i);
    text(canvas, label, point, ink, r * math.min(1.28, 2.8 / label.length));
  }

  @override
  bool shouldRepaint(Diagram old) => true;
}
