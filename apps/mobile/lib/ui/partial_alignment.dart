import 'dart:io';
import 'dart:math' as math;

import 'package:shooting_companion_photo_geometry/photo_geometry.dart';

import '../detection/partial.dart';
import 'board.dart';
import 'common.dart';

part 'partial_canvas.dart';

typedef _Placement = (List<NormalizedPoint>, int, bool);

/// Use the actual, EXIF-corrected working image, never an assumed square image.
class PartialAlignmentScreen extends StatefulWidget {
  const PartialAlignmentScreen(this.photo, this.work, {this.analysisEnabled = false, super.key});
  final File photo;
  final Work work;
  final bool analysisEnabled;

  @override
  State<PartialAlignmentScreen> createState() => _PartialAlignmentState();
}

class _PartialAlignmentState extends State<PartialAlignmentScreen> {
  final points = <NormalizedPoint>[];
  final history = <_Placement>[];
  final view = TransformationController();
  late final Future<Size> size;
  late int ring;
  bool showLines = true;
  bool perspective = false;
  Offset? drag;
  int get count => perspective ? 5 : 3;
  Work get w => widget.work;
  @override
  void initState() {
    super.initState();
    ring = w.spec.rule.key == 'precision' ? 7 : 9;
    if (w.partial && w.aligned) {
      final anchor = w.anchor!;
      ring = anchor['ring'];
      perspective = anchor['version'] == 2;
      points.addAll(rows(anchor['points'], NormalizedPoint.fromJson));
    }
    size = boardPhotoSize(widget.photo);
  }

  @override
  void dispose() {
    view.dispose();
    super.dispose();
  }

  void remember() {
    if (history.length == 100) history.removeAt(0);
    history.add((List.of(points), ring, perspective));
  }

  void change(VoidCallback apply) => setState(() {
    remember();
    apply();
    showLines = true;
  });

  void undo() => setState(() {
    final before = history.removeLast();
    points
      ..clear()
      ..addAll(before.$1);
    ring = before.$2;
    perspective = before.$3;
    showLines = true;
  });

  void place(Offset at, Size rendered) {
    final p = NormalizedPoint(at.dx / rendered.width, at.dy / rendered.height);
    if (!p.isInsideImage || !showLines) return;
    change(() {
      if (points.length < count) {
        points.add(p);
      } else {
        points[_nearest(points, at, rendered)] = p;
      }
    });
  }

  void move(int i, Offset at, Size rendered) {
    final next = NormalizedPoint(
      (at.dx / rendered.width).clamp(0, 1).toDouble(),
      (at.dy / rendered.height).clamp(0, 1).toDouble(),
    );
    setState(() {
      if (drag == null) remember();
      drag = _offset(next, rendered);
      if (i >= 0) {
        points[i] = next;
      } else {
        final start = history.last.$1;
        final center = _offset(start.first, rendered);
        final radius = (_offset(start[1], rendered) - center).distance;
        if (radius > 1) resize(start, (drag! - center).distance / radius);
      }
    });
  }

  void finish(bool commit) {
    if (drag == null || !mounted) return;
    setState(() => drag = null);
    if (!commit) undo();
  }

  void resize(List<NormalizedPoint> original, double factor) {
    final c = original.first;
    final scaled = [
      c,
      for (final p in original.skip(1))
        NormalizedPoint(c.x + (p.x - c.x) * factor, c.y + (p.y - c.y) * factor),
    ];
    if (scaled.every((p) => p.isInsideImage)) {
      points
        ..clear()
        ..addAll(scaled);
    }
  }

  void setPerspective(bool value) => change(() {
    perspective = value;
    // A previous pair was allowed on either side of the centre. Reuse it
    // only when it already follows the printed clockwise axes.
    if (value && points.length >= 2) {
      final c = points.first, a = points[1];
      if (a.x <= c.x || (a.y - c.y).abs() > .6 * (a.x - c.x)) {
        points.length = 1;
      } else if (points.length >= 3) {
        final b = points[2];
        if (b.y <= c.y || (b.x - c.x).abs() > .6 * (b.y - c.y)) points.length = 2;
      }
    }
    if (points.length > count) points.length = count;
  });

  String label(int n) =>
      n == 7 && w.spec.rule.key == 'precision' ? 'Ring 7 · zwarte rand' : 'Ring $n';

  Future<void> selectRing() async {
    final value = await menu(context, 'Kies de zichtbare ring', [
      for (final z in w.spec.rule.target!.rings)
        (z.value, label(z.value), z.value == ring ? Icons.check : Icons.circle_outlined),
    ]);
    if (mounted && value != null && value != ring) change(() => ring = value);
  }

  Widget content(Size original) {
    Json? anchor;
    String? error;
    if (points.length == count) {
      try {
        anchor = circleAlignment(
          rule: w.spec.rule,
          photo: w.photo!,
          turns: w.turns,
          ring: ring,
          width: original.width.toInt(),
          height: original.height.toInt(),
          points: points,
        );
      } on FormatException catch (e) {
        error = e.message;
      }
    }
    final ready = anchor != null;
    final step = switch (points.length) {
      0 => 'Tik op het midden',
      1 when perspective => 'Ring $ring · tik rechts',
      2 when perspective => 'Ring $ring · tik onder',
      3 when perspective => 'Ring $ring · tik links',
      4 when perspective => 'Ring $ring · tik boven',
      1 => 'Tik op de rand van ring $ring',
      2 => 'Tik een kwartslag verder',
      _ => error == null ? 'Controleer de ringen' : 'Pas de punten aan',
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deelfoto'),
        actions: [
          IconButton(
            tooltip: 'Ongedaan maken',
            onPressed: history.isEmpty ? null : undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Opnieuw beginnen',
            onPressed: () => change(() {
              points.clear();
              view.value = Matrix4.identity();
            }),
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      bottomNavigationBar: ActionBar(
        child: FilledButton.icon(
          icon: const Icon(Icons.check),
          label: const Text('Ringen kloppen'),
          onPressed: ready ? () => Navigator.pop(context, anchor) : null,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: pad,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed: selectRing,
                  label: Text(label(ring)),
                  icon: const Icon(Icons.expand_more),
                ),
                FilterChip(
                  label: const Text('Schuin'),
                  selected: perspective,
                  onSelected: setPerspective,
                ),
              ],
            ),
            smallGap,
            Text(step, style: heading),
            smallGap,
            LayoutBuilder(
              builder: (context, box) {
                final height = (MediaQuery.sizeOf(context).height * .51).clamp(225.0, 620.0);
                final display = applyBoxFit(
                  BoxFit.contain,
                  original,
                  Size(box.maxWidth, height),
                ).destination;
                return Center(child: photoCanvas(original, display, anchor));
              },
            ),
            Wrap(
              alignment: WrapAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: 'Ringen kleiner',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: points.length < 2
                      ? null
                      : () => change(() => resize(points, 1 / 1.005)),
                ),
                IconButton(
                  tooltip: 'Ringen groter',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: points.length < 2 ? null : () => change(() => resize(points, 1.005)),
                ),
                IconButton(
                  tooltip: showLines ? 'Verberg lijnen' : 'Toon lijnen',
                  icon: Icon(showLines ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => showLines = !showLines),
                ),
                IconButton(
                  tooltip: 'Volledige foto',
                  icon: const Icon(Icons.fit_screen),
                  onPressed: () => view.value = Matrix4.identity(),
                ),
              ],
            ),
            if (error != null) Notice(error, warn: true),
            Text(
              ready
                  ? 'Sleep een punt om te corrigeren. Zoom met twee vingers. Bevestig alleen als de ringen overal samenvallen.'
                  : perspective
                  ? 'Gebruik de vier cijferassen op dezelfde ring, met de klok mee. Alle vier de punten moeten in beeld zijn.'
                  : 'Gebruik twee punten op dezelfde ring. Sleep om bij te stellen. Kies Schuin voor een schuine foto met zichtbare cijferassen.',
            ),
            if (ready && widget.analysisEnabled) ...[
              smallGap,
              Text(
                visibleWindow(w.spec.rule.target!, anchor) == null
                    ? 'Duid zelf punten aan. Automatisch zoeken vraagt minstens twee volledige ringen.'
                    : 'Automatisch zoeken is beperkt tot het middenvlak. Controleer ook de zichtbare randen.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Size>(
    future: size,
    builder: (ctx, snap) => snap.hasData
        ? content(snap.data!)
        : Scaffold(
            appBar: AppBar(title: const Text('Deelfoto')),
            body: Center(
              child: snap.hasError
                  ? const Notice('Foto niet leesbaar. Open een andere foto.', warn: true)
                  : const CircularProgressIndicator(),
            ),
          ),
  );
}
