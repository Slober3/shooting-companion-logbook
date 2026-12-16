part of '../board.dart';

class AlignmentScreen extends StatefulWidget {
  const AlignmentScreen(this.photo, this.work, {super.key});
  final File photo;
  final Work work;
  @override
  State<AlignmentScreen> createState() => _AlignmentState();
}

class _AlignmentState extends State<AlignmentScreen> {
  final view = TransformationController();
  late final Future<Size> original;
  final points = <g.NormalizedPoint>[];
  static const labels = ['linksboven', 'rechtsboven', 'rechtsonder', 'linksonder'];
  int? dragging;
  g.NormalizedPoint? preview;
  Json? result;
  String? error;

  @override
  void initState() {
    super.initState();
    original = boardPhotoSize(widget.photo);
    final work = widget.work;
    if (work.aligned && !work.partial && work.anchor != null) {
      points.addAll(rows(work.anchor!['corners'], g.NormalizedPoint.fromJson));
      _calculate();
    }
  }

  @override
  void dispose() {
    view.dispose();
    super.dispose();
  }

  void _calculate() {
    result = null;
    error = null;
    if (points.length != 4) return;
    try {
      result = manualAlignment(widget.work, points);
    } on Exception {
      error = 'Controleer de volgorde en versleep de hoeken.';
    }
  }

  Widget _anchors(Size size, double scale) {
    Offset pos(g.NormalizedPoint p) => Offset(p.x * size.width, p.y * size.height);
    g.NormalizedPoint point(Offset p) => g.NormalizedPoint(
      (p.dx / size.width).clamp(0, 1).toDouble(),
      (p.dy / size.height).clamp(0, 1).toDouble(),
    );
    int? pick(Offset p) {
      int? best;
      var distance = 24 / scale;
      for (final (i, corner) in points.indexed) {
        final d = (pos(corner) - p).distance;
        if (d <= distance) {
          best = i;
          distance = d;
        }
      }
      return best;
    }

    void tap(Offset at) {
      if (points.length >= 4) return;
      setState(() {
        points.add(point(at));
        _calculate();
      });
    }

    final anchors = [for (final (i, p) in points.indexed) pos(i == dragging ? preview! : p)];
    final radius = 12 / scale;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        PointGesture<int>: GestureRecognizerFactoryWithHandlers<PointGesture<int>>(
          PointGesture<int>.new,
          (r) => r
            ..pick = pick
            ..tap = tap
            ..preview = (i, at) {
              setState(() {
                dragging = i;
                preview = point(at);
              });
            }
            ..finish = (commit) => setState(() {
              if (commit && dragging != null && dragging! < points.length) {
                points[dragging!] = preview!;
                _calculate();
              }
              dragging = null;
              preview = null;
            }),
        ),
      },
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (result != null && dragging == null)
            Positioned.fill(
              child: CustomPaint(
                painter: Diagram(
                  Work(
                    widget.work.spec,
                    photo: widget.work.photo,
                    turns: widget.work.turns,
                    anchor: result,
                  ),
                  scale: scale,
                ),
              ),
            ),
          for (final (i, p) in anchors.indexed)
            Positioned(
              left: p.dx - radius,
              top: p.dy - radius,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: i == dragging ? mint : ochre,
                  shape: BoxShape.circle,
                  border: Border.all(width: 1.3 / scale, color: ink),
                ),
                child: SizedBox.square(
                  dimension: radius * 2,
                  child: Center(
                    child: Text(
                      '${i + 1}',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.bold,
                        fontSize: 13 / scale,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.work.spec.rule.target!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vier hoeken'),
        actions: [
          IconButton(
            tooltip: 'Laatste terug',
            icon: const Icon(Icons.undo),
            onPressed: points.isEmpty
                ? null
                : () => setState(() {
                    points.removeLast();
                    _calculate();
                  }),
          ),
          IconButton(
            tooltip: 'Opnieuw',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              view.value = Matrix4.identity();
              points.clear();
              _calculate();
            }),
          ),
        ],
      ),
      bottomNavigationBar: ActionBar(
        child: FilledButton(
          onPressed: result == null || dragging != null
              ? null
              : () => Navigator.pop(context, result),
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
            FutureBuilder<Size>(
              future: original,
              builder: (ctx, snap) {
                if (snap.hasError) return const Notice('Foto niet leesbaar.', warn: true);
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                return LayoutBuilder(
                  builder: (ctx, b) {
                    final display = applyBoxFit(
                      BoxFit.contain,
                      snap.data!,
                      Size(b.maxWidth, MediaQuery.sizeOf(ctx).height * .5),
                    ).destination;
                    return Center(
                      child: SizedBox.fromSize(
                        size: display,
                        child: ValueListenableBuilder<Matrix4>(
                          valueListenable: view,
                          child: Image.file(
                            widget.photo,
                            fit: BoxFit.fill,
                            cacheWidth: math.min(snap.data!.width.toInt(), 2000),
                          ),
                          builder: (ctx, matrix, photo) => Stack(
                            fit: StackFit.expand,
                            children: [
                              MediaQuery(
                                data: MediaQuery.of(ctx).copyWith(
                                  gestureSettings: matrix.storage[0] > 1
                                      ? const DeviceGestureSettings(touchSlop: 3)
                                      : null,
                                ),
                                child: InteractiveViewer(
                                  transformationController: view,
                                  minScale: 1,
                                  maxScale: 12,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [photo!, _anchors(display, matrix.storage[0])],
                                  ),
                                ),
                              ),
                              if (preview != null)
                                PointLoupe(
                                  MatrixUtils.transformPoint(
                                    matrix,
                                    Offset(preview!.x * display.width, preview!.y * display.height),
                                  ),
                                  display,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            gap,
            if (error != null) Notice(error!, warn: true),
            const Text(
              'Versleep een hoek om hem te corrigeren. Zoom met twee vingers. Bevestig alleen als de ringen samenvallen met de foto.',
            ),
          ],
        ),
      ),
    );
  }
}
