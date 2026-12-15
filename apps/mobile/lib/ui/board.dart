import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:shooting_companion_photo_geometry/photo_geometry.dart' as g;
import 'package:shooting_companion_domain/domain.dart' as domain;

import '../detection/analysis.dart';
import 'common.dart';

class Coordinates {
  Coordinates(this.work, this.size)
    : target = work.spec.rule.target!,
      matrix = work.anchor == null
          ? null
          : g.ProjectiveTransform(List<double>.from(work.anchor!['matrix']));
  final Work work;
  final Size size;
  final domain.TargetProfile target;
  final g.ProjectiveTransform? matrix;
  late final inverse = matrix?.inverse();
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
    final point = physical(position);
    if (point.dx.abs() > target.physicalCardWidthMm / 2 ||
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

class Diagram extends CustomPainter {
  Diagram(this.work, {this.lines = true, this.selected, this.scale = 1});
  final Work work;
  final bool lines;
  final String? selected;
  final double scale;
  void text(Canvas canvas, String value, Offset at, Color color, double size) {
    final label = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, at - Offset(label.width / 2, label.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final coord = Coordinates(work, size);
    final target = coord.target;
    final blank = work.photo == null;
    final paint = Paint();
    if (blank) canvas.drawRect(Offset.zero & size, paint..color = const Color(0xfffbf7e9));
    if (lines || blank) {
      final centers = target.bulls.isEmpty
          ? [(0.0, 0.0, '')]
          : [
              for (final b in target.bulls)
                (b.centerXMm, b.centerYMm, b.role == domain.TargetBullRole.sighter ? 'P' : b.label),
            ];
      for (final (x, y, label) in centers) {
        final center = coord.image(x, y);
        if (blank && target.blackOuterDiameterMm != null) {
          canvas.drawCircle(
            center,
            size.width * target.blackOuterDiameterMm! / 2 / target.physicalCardWidthMm,
            paint
              ..color = const Color(0xff253331)
              ..style = PaintingStyle.fill,
          );
        }
        for (final ring in target.rings) {
          final radius = ring.outerDiameterMm / 2;
          final dark = ring.outerDiameterMm <= (target.blackOuterDiameterMm ?? 0);
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = (blank ? 0.8 : 1.05) / math.sqrt(scale)
            ..color = blank ? (dark ? Colors.white70 : Colors.blueGrey) : const Color(0x9900cdae);
          if (blank) {
            canvas.drawCircle(center, size.width * radius / target.physicalCardWidthMm, paint);
          } else {
            final path = Path();
            final steps = target.bulls.isEmpty ? 100 : 32;
            for (int j = 0; j <= steps; j++) {
              final a = j * 2 * math.pi / steps;
              final p = coord.image(x + math.cos(a) * radius, y + math.sin(a) * radius);
              if (j == 0) {
                path.moveTo(p.dx, p.dy);
              } else {
                path.lineTo(p.dx, p.dy);
              }
            }
            canvas.drawPath(path, paint);
          }
        }
        if (label.isNotEmpty) {
          text(
            canvas,
            label,
            coord.image(x - 19, y - 20),
            label == 'P' ? Colors.blueGrey : petrol,
            7,
          );
        }
      }
    }
    for (final (index, m) in work.marks.indexed) {
      if (m.miss || m.choice == Choice.excluded) continue;
      final center = coord.image(m.x, m.y);
      final active = selected == m.id;
      final color = switch (m.choice) {
        Choice.pending => ochre,
        Choice.proposed => const Color(0xffb3deff),
        _ => mint,
      };
      final unit = 1 / scale;
      final radius = (active ? 11 : 8) * unit;
      canvas.drawCircle(
        center,
        radius + 2 * unit,
        paint
          ..style = PaintingStyle.fill
          ..color = ink,
      );
      canvas.drawCircle(center, radius, paint..color = color);
      if (active) {
        canvas.drawCircle(
          center,
          radius + 4 * unit,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * unit
            ..color = Colors.white,
        );
      }
      final pending = m.choice == Choice.pending;
      text(
        canvas,
        pending
            ? (m.reason == 'Scoregrens' ? '◇' : '?')
            : m.count > 1
            ? '${m.count}×'
            : m.badge(work.spec.rule, index),
        center,
        ink,
        10 * unit,
      );
    }
  }

  @override
  bool shouldRepaint(Diagram old) => true;
}

enum Tool { inspect, add, move }

class Board extends StatefulWidget {
  const Board(this.work, this.file, this.update, this.inspect, {super.key, this.focus});
  final Work work;
  final File? file;
  final void Function(Mark mark, bool add) update;
  final void Function(Mark mark) inspect;
  final String? focus;
  @override
  State<Board> createState() => BoardState();
}

class BoardState extends State<Board> {
  final view = TransformationController();
  late Size size;
  Size? natural;
  bool lines = false;
  bool markers = true;
  Tool tool = Tool.inspect;
  String? selected;
  late Future<Size?> ratio;
  Work get w => widget.work;
  @override
  void initState() {
    super.initState();
    ratio = _size();
  }

  @override
  void didUpdateWidget(Board oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.file?.path != oldWidget.file?.path) {
      natural = null;
      selected = null;
      tool = Tool.inspect;
      view.value = Matrix4.identity();
      ratio = _size();
    }
  }

  @override
  void dispose() {
    view.dispose();
    super.dispose();
  }

  Future<Size?> _size() async {
    if (widget.file == null) return null;
    final stream = ResizeImage.resizeIfNeeded(
      1200,
      null,
      FileImage(widget.file!),
    ).resolve(ImageConfiguration.empty);
    final complete = Completer<Size?>();
    late ImageStreamListener listener;
    listener = ImageStreamListener(
      (image, _) {
        if (!complete.isCompleted) {
          complete.complete(Size(image.image.width.toDouble(), image.image.height.toDouble()));
        }
        image.dispose();
        stream.removeListener(listener);
      },
      onError: (Object error, StackTrace? stack) {
        if (!complete.isCompleted) complete.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return complete.future;
  }

  void focus(double x, double y, {double zoom = 5, String? id}) {
    if (natural == null) return;
    final pos = Coordinates(w, size).image(x, y);
    final dx = (size.width / 2 - pos.dx * zoom).clamp(size.width * (1 - zoom), 0.0).toDouble();
    final dy = (size.height / 2 - pos.dy * zoom).clamp(size.height * (1 - zoom), 0.0).toDouble();
    view.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
    setState(() {
      selected = id;
      markers = true;
      tool = Tool.inspect;
    });
  }

  void relocate(Mark m) {
    focus(m.x, m.y, id: m.id);
    setState(() => tool = Tool.move);
  }

  void tap(Offset at) {
    if (!markers) return;
    final coord = Coordinates(w, size);
    if (tool == Tool.inspect) {
      Mark? nearest;
      var best = 26 / view.value.getMaxScaleOnAxis();
      for (final m in w.marks.where((m) => !m.miss && m.choice != Choice.excluded)) {
        final d = (coord.image(m.x, m.y) - at).distance;
        if (d <= best) {
          best = d;
          nearest = m;
        }
      }
      if (nearest != null) {
        focus(nearest.x, nearest.y, id: nearest.id);
        widget.inspect(nearest);
      }
      return;
    }
    final moving = tool == Tool.move;
    final current = w.marks.where((m) => m.id == selected).firstOrNull;
    if (moving && current == null) return;
    final m = moving ? Mark.read(current!.json()) : Mark();
    if (!coord.place(m, at)) {
      message(context, 'Kies een positie binnen de kaart of een wedstrijdvak.');
      return;
    }
    widget.update(m, !moving);
    setState(() {
      selected = m.id;
      tool = Tool.inspect;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Size?>(
    future: ratio,
    builder: (ctx, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
      }
      if (widget.file != null && snap.data == null) {
        return const Notice('De originele foto kan niet worden geopend.', warn: true);
      }
      final t = w.spec.rule.target!;
      natural = snap.data ?? Size(t.physicalCardWidthMm, t.physicalCardHeightMm);
      return Column(
        children: [
          LayoutBuilder(
            builder: (ctx, b) {
              final maxH = math.min(500.0, MediaQuery.sizeOf(context).height * .5);
              size = applyBoxFit(BoxFit.contain, natural!, Size(b.maxWidth, maxH)).destination;
              return Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: SizedBox.fromSize(
                    size: size,
                    child: InteractiveViewer(
                      transformationController: view,
                      maxScale: 15,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => tap(d.localPosition),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (widget.file != null)
                              Image.file(widget.file!, fit: BoxFit.fill, cacheWidth: 1600),
                            if (markers)
                              ValueListenableBuilder<Matrix4>(
                                valueListenable: view,
                                builder: (_, v, _) => CustomPaint(
                                  painter: Diagram(
                                    w,
                                    lines: lines,
                                    selected: selected,
                                    scale: v.getMaxScaleOnAxis(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (tool != Tool.inspect) ...[
            smallGap,
            Notice(
              tool == Tool.add
                  ? 'Tik op de kaart om een punt toe te voegen.'
                  : 'Tik op de nieuwe positie.',
              action: () => setState(() => tool = Tool.inspect),
              label: 'Annuleren',
            ),
          ],
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => setState(() {
                  markers = true;
                  tool = Tool.add;
                }),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text('Punt'),
              ),
              IconButton(
                tooltip: 'Inzoomen',
                onPressed: () {
                  final target = Coordinates(
                    w,
                    size,
                  ).physical(view.toScene(size.center(Offset.zero)));
                  focus(
                    target.dx,
                    target.dy,
                    zoom: math.min(15, view.value.getMaxScaleOnAxis() * 2),
                    id: selected,
                  );
                },
                icon: const Icon(Icons.zoom_in),
              ),
              IconButton(
                tooltip: 'Volledige kaart',
                onPressed: () => view.value = Matrix4.identity(),
                icon: const Icon(Icons.zoom_out_map),
              ),
              if (widget.file != null)
                IconButton(
                  tooltip: 'Ringlijnen',
                  isSelected: lines,
                  onPressed: () => setState(() {
                    markers = true;
                    lines = !lines;
                  }),
                  icon: const Icon(Icons.layers_outlined),
                ),
              if (widget.file != null)
                IconButton(
                  tooltip: markers ? 'Alleen foto' : 'Markeringen tonen',
                  onPressed: () => setState(() {
                    markers = !markers;
                    tool = Tool.inspect;
                  }),
                  icon: Icon(markers ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class AlignmentScreen extends StatefulWidget {
  const AlignmentScreen(this.photo, this.work, {super.key});
  final File photo;
  final Work work;
  @override
  State<AlignmentScreen> createState() => _AlignmentState();
}

class _AlignmentState extends State<AlignmentScreen> {
  final points = <g.NormalizedPoint>[];
  Json? result;
  static const labels = ['linksboven', 'rechtsboven', 'rechtsonder', 'linksonder'];
  String? error;
  void add(Offset p, Size size) {
    if (points.length >= 4) return;
    setState(() {
      error = null;
      points.add(g.NormalizedPoint(p.dx / size.width, p.dy / size.height));
      if (points.length == 4) {
        try {
          result = manualAlignment(widget.work, points);
        } catch (_) {
          error = 'Ongeldige vierhoek. Pas de hoeken aan.';
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.work.spec.rule.target!;
    return Scaffold(
      appBar: AppBar(title: const Text('Kaart uitlijnen')),
      bottomNavigationBar: ActionBar(
        child: FilledButton(
          onPressed: result == null ? null : () => Navigator.pop(context, result),
          child: const Text('Schaal en ringen kloppen'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: pad,
          children: [
            Text(
              points.length == 4
                  ? 'Controleer de ringlijnen'
                  : 'Tik op de hoek ${labels[points.length]}',
              style: heading,
            ),
            smallGap,
            Text(
              '${widget.work.spec.rule.name} · ${formatNumber(t.physicalCardWidthMm)} × ${formatNumber(t.physicalCardHeightMm)} mm',
            ),
            gap,
            InteractiveViewer(
              maxScale: 10,
              child: Stack(
                children: [
                  Image.file(widget.photo, cacheWidth: 1500),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (ctx, box) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => add(d.localPosition, box.biggest),
                        child: Stack(
                          children: [
                            if (result != null)
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: Diagram(
                                    Work(
                                      widget.work.spec,
                                      photo: widget.work.photo,
                                      anchor: result,
                                      turns: widget.work.turns,
                                    ),
                                  ),
                                ),
                              ),
                            for (final (i, p) in points.indexed)
                              Positioned(
                                left: p.x * box.maxWidth - 10,
                                top: p.y * box.maxHeight - 10,
                                child: CircleAvatar(
                                  radius: 10,
                                  backgroundColor: ochre,
                                  child: Text(
                                    '${i + 1}',
                                    style: const TextStyle(color: ink, fontSize: 12),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            gap,
            if (error != null) Notice(error!, warn: true),
            Pair(
              OutlinedButton(
                onPressed: points.isEmpty
                    ? null
                    : () => setState(() {
                        points.removeLast();
                        result = null;
                        error = null;
                      }),
                child: const Text('Laatste terug'),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  points.clear();
                  result = null;
                  error = null;
                }),
                child: const Text('Opnieuw'),
              ),
            ),
            gap,
            const Notice(
              'Gebruik alle vier de papierhoeken in de volgorde van de kaart. Kloppen de afmetingen of ringen niet? Bewaar de foto en voer een bekend resultaat handmatig in.',
            ),
          ],
        ),
      ),
    );
  }
}
