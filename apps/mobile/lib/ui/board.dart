import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:shooting_companion_photo_geometry/photo_geometry.dart' as g;
import 'package:shooting_companion_domain/domain.dart' as domain;

import '../detection/analysis.dart';
import 'common.dart';

part 'board/diagram.dart';
part 'board/gestures.dart';
part 'board/layers.dart';
part 'board/alignment.dart';

enum Tool { inspect, add, move }

/// Read dimensions from the oriented working copy without a second decode.
/// The painter and pointer math use its exact aspect, even for cropped photos.
Future<Size> boardPhotoSize(File photo) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(photo.path);
  try {
    final meta = await ui.ImageDescriptor.encoded(buffer);
    try {
      return Size(meta.width.toDouble(), meta.height.toDouble());
    } finally {
      meta.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

class Board extends StatefulWidget {
  const Board(this.work, this.file, this.update, this.inspect, {super.key, this.book});
  final Work work;
  final File? file;
  final void Function(Mark mark, bool add) update;
  final void Function(Mark mark) inspect;
  final Logbook? book;
  @override
  State<Board> createState() => BoardState();
}

class BoardState extends State<Board> {
  final view = TransformationController();
  Size size = Size.zero;
  bool lines = true, markers = true;
  Tool tool = Tool.inspect;
  String? selected;
  int? outerValue;
  Future<Size>? ratio;
  late _DotSize _dot;
  late String _page;
  Mark? _drag;
  Offset? _preview;
  Work get w => widget.work;
  double get _zoom => view.value.storage[0]; // InteractiveViewer uses unrotated, uniform XY scale.
  String get _viewId => '${widget.file?.path}|${w.photo}|${w.turns}|${w.spec.rule.version}';

  @override
  void initState() {
    super.initState();
    _dot = _DotSize.read(widget.book?.prefs['markerSize']);
    _page = _viewId;
    ratio = widget.file == null ? null : boardPhotoSize(widget.file!);
  }

  @override
  void didUpdateWidget(Board oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_viewId != _page) {
      _page = _viewId;
      _drag = null;
      _preview = null;
      selected = null;
      outerValue = null;
      lines = markers = true;
      tool = Tool.inspect;
      view.value = Matrix4.identity();
      ratio = widget.file == null ? null : boardPhotoSize(widget.file!);
    } else if (oldWidget.work != w || selected != null && !_visible.any((m) => m.id == selected)) {
      // A replacement snapshot (undo) must not be edited by a stale touch.
      _drag = null;
      _preview = null;
      selected = null;
      tool = Tool.inspect;
    }
  }

  Iterable<Mark> get _visible => w.marks.where((m) => !m.miss && m.choice != Choice.excluded);

  @override
  void dispose() {
    view.dispose();
    super.dispose();
  }

  void _configure(VoidCallback apply) => setState(apply);
  Future<void> _saveSize(_DotSize size) async {
    try {
      await widget.book?.setPref('markerSize', size.key);
    } catch (_) {
      if (mounted) message(context, 'De puntgrootte kon niet worden onthouden.');
    }
  }

  void _center(Offset pos, double zoom) {
    final scale = zoom.clamp(w.partial ? .5 : 1.0, 20.0).toDouble();
    double shift(double width, double x) {
      if (scale <= 1) return width * (1 - scale) / 2;
      return (width / 2 - x * scale).clamp(width * (1 - scale), 0.0).toDouble();
    }

    view.value = Matrix4.identity()
      ..translateByDouble(shift(size.width, pos.dx), shift(size.height, pos.dy), 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  void focus(double x, double y, {double zoom = 5, String? id}) {
    if (size.isEmpty) return;
    final coord = Coordinates(w, size);
    if (coord.photoOnly) {
      final m = _visible.where((m) => m.id == id).firstOrNull;
      if (m != null) _focusAt(coord.position(m), zoom, id);
      return;
    }
    _focusAt(coord.image(x, y), zoom, id);
  }

  void focusPhoto(double u, double v, {double zoom = 5, String? id}) {
    if (size.isEmpty) return;
    _focusAt(Offset(u * size.width, v * size.height), zoom, id);
  }

  void _focusAt(Offset point, double zoom, String? id) {
    _center(point, zoom);
    setState(() {
      selected = id;
      markers = true;
      tool = Tool.inspect;
    });
  }

  void relocate(Mark m) {
    _focusAt(Coordinates(w, size).position(m), math.max(5, _zoom), m.id);
    setState(() => tool = Tool.move);
  }

  void _magnify(double factor) {
    final active = _visible.where((m) => m.id == selected).firstOrNull;
    final from = active == null || factor < 1
        ? view.toScene(size.center(Offset.zero))
        : Coordinates(w, size).position(active);
    _center(from, _zoom * factor);
  }

  List<Mark> _near(Offset at) {
    if (!markers || tool != Tool.inspect) return [];
    final coord = Coordinates(w, size);
    final hits = <(Mark, double)>[];
    for (final m in _visible) {
      final distance = (coord.position(m) - at).distance * _zoom;
      if (distance <= _dot.radius + 7) hits.add((m, distance));
    }
    hits.sort((a, b) => a.$2.compareTo(b.$2));
    // A precisely tapped point wins. For practically indistinguishable
    // marks, let the user choose instead of moving a neighbouring point.
    return [
      for (final p in hits)
        if (p.$2 - hits.first.$2 < 5) p.$1,
    ];
  }

  Mark? _pick(Offset at) {
    final near = _near(at);
    return near.length == 1 ? near.first : null;
  }

  Future<void> _tap(Offset at) async {
    if (!markers) return;
    final near = _near(at);
    if (near.length == 1) {
      widget.inspect(near.first);
    } else if (near.isNotEmpty) {
      final first = near.first;
      _focusAt(Coordinates(w, size).position(first), math.max(6, _zoom * 2), null);
      final mark = await menu<Mark>(context, 'Welk punt?', [
        for (final m in near)
          (
            m,
            '${m.caption(w.spec.rule, w.marks.indexOf(m))}${w.spec.rule.isBr ? ' · punt ${w.marks.indexOf(m) + 1}' : ''}',
            Icons.touch_app_outlined,
          ),
      ]);
      if (mounted && mark != null && _visible.contains(mark)) widget.inspect(mark);
    } else {
      final moving = tool == Tool.move;
      final current = moving ? _visible.where((m) => m.id == selected).firstOrNull : null;
      if (!moving || current != null) _place(current, at);
    }
  }

  void _place(Mark? current, Offset at) {
    final m = current == null ? Mark() : Mark.read(current.json());
    if (!Coordinates(w, size).place(m, at)) {
      message(
        context,
        w.spec.rule.isBr
            ? 'Kies een positie in een wedstrijdvak.'
            : 'Kies een positie binnen de zichtbare kaart.',
      );
      return;
    }
    widget.update(m, current == null);
    setState(() {
      selected = m.id;
      if (tool == Tool.move) tool = Tool.inspect;
    });
  }

  void _previewDrag(Mark mark, Offset at) {
    if (!_visible.contains(mark)) return;
    setState(() {
      _drag = mark;
      selected = mark.id;
      _preview = at;
    });
  }

  void _finishDrag(bool commit) {
    final mark = _drag, pos = _preview;
    if (mark == null || pos == null || !mounted) return;
    setState(() {
      _drag = null;
      _preview = null;
    });
    if (commit && _visible.contains(mark)) _place(mark, pos);
  }

  Widget _viewer(Size natural) {
    final extra = w.partial;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.fromSize(
        size: size,
        child: ColoredBox(
          color: ink,
          child: ValueListenableBuilder<Matrix4>(
            valueListenable: view,
            builder: (context, matrix, child) {
              final zoom = _zoom;
              final pos = _preview;
              return Stack(
                fit: StackFit.expand,
                children: [
                  // When zoomed, let image panning win over page scrolling.
                  MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      gestureSettings: zoom > 1 ? const DeviceGestureSettings(touchSlop: 3) : null,
                    ),
                    child: InteractiveViewer(
                      transformationController: view,
                      minScale: extra ? .5 : 1,
                      maxScale: 20,
                      boundaryMargin: extra
                          ? EdgeInsets.symmetric(
                              horizontal: size.width / 2 / zoom,
                              vertical: size.height / 2 / zoom,
                            )
                          : EdgeInsets.zero,
                      child: RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        gestures: {
                          PointGesture<Mark>:
                              GestureRecognizerFactoryWithHandlers<PointGesture<Mark>>(
                                PointGesture<Mark>.new,
                                (r) => r
                                  ..pick = _pick
                                  ..tap = _tap
                                  ..preview = _previewDrag
                                  ..finish = _finishDrag,
                              ),
                        },
                        child: child,
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: Diagram(
                        w,
                        lines: lines,
                        markers: markers,
                        selected: selected,
                        scale: zoom,
                        radius: _dot.radius,
                        moving: pos,
                        outerValue: outerValue,
                        transform: matrix,
                      ),
                    ),
                  ),
                  if (pos != null && size.shortestSide > 106 && (Offset.zero & size).contains(pos))
                    PointLoupe(MatrixUtils.transformPoint(matrix, pos), size),
                ],
              );
            },
            child: widget.file == null
                ? const SizedBox.expand()
                : Image.file(
                    widget.file!,
                    fit: BoxFit.fill,
                    cacheWidth: math.min(2000, natural.width.toInt()),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Size?>(
    future: ratio,
    builder: (ctx, snap) {
      if (widget.file != null && snap.connectionState != ConnectionState.done) {
        return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
      }
      if (widget.file != null && snap.data == null) {
        return const Notice('De originele foto kan niet worden geopend.', warn: true);
      }
      final t = w.spec.rule.target;
      if (snap.data == null && t == null) {
        return const Notice('Voeg een foto toe of kies een kaarttype.');
      }
      final natural = widget.file != null
          ? snap.data!
          : Size(t!.physicalCardWidthMm, t.physicalCardHeightMm);
      return Column(
        children: [
          LayoutBuilder(
            builder: (ctx, b) {
              final maxH = math.min(500.0, MediaQuery.sizeOf(context).height * .48);
              size = applyBoxFit(BoxFit.contain, natural, Size(b.maxWidth, maxH)).destination;
              return Center(child: _viewer(natural));
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!markers || tool != Tool.inspect || _visible.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: tool == Tool.inspect
                        ? null
                        : Theme.of(ctx).colorScheme.primaryContainer,
                  ),
                  onPressed: () => setState(() {
                    markers = true;
                    tool = tool == Tool.inspect ? Tool.add : Tool.inspect;
                  }),
                  icon: Icon(tool == Tool.inspect ? Icons.add : Icons.close),
                  label: Text(tool == Tool.inspect ? 'Punt' : 'Stop'),
                ),
              IconButton(
                tooltip: 'Uitzoomen',
                onPressed: () => _magnify(.5),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              ValueListenableBuilder<Matrix4>(
                valueListenable: view,
                builder: (ctx, v, _) => TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(50, 48),
                  ),
                  onPressed: () => view.value = Matrix4.identity(),
                  child: Tooltip(
                    message: 'Volledige kaart',
                    child: Text('${(_zoom * 100).round()}%'),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Inzoomen',
                onPressed: () => _magnify(2),
                icon: const Icon(Icons.add_circle_outline),
              ),
              IconButton(
                tooltip: 'Lagen en puntgrootte',
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  showDragHandle: true,
                  builder: (_) => _Layers(this),
                ),
                icon: const Icon(Icons.layers_outlined),
              ),
            ],
          ),
          if (!markers || tool != Tool.inspect)
            Text(
              !markers
                  ? 'Punten verborgen · tik op + Punt om door te gaan.'
                  : tool == Tool.move
                  ? 'Tik op de nieuwe positie.'
                  : 'Elke tik voegt toe, ook naast een ander punt.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      );
    },
  );
}
