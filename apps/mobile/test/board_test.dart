import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/ui/board.dart';
import 'package:shooting_companion_logbook/ui/common.dart';

Future<void> waitForImage(WidgetTester t) async {
  for (int i = 0; i < 20 && find.byType(InteractiveViewer).evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
  expect(find.byType(InteractiveViewer), findsOneWidget);
}

void main() {
  late Work work;
  late List<Mark> inspected;
  late int writes;
  final viewer = find.byType(InteractiveViewer);

  setUp(() {
    work = Work(Spec(rule: Rule.precision, measure: '.22 LR'));
    inspected = [];
    writes = 0;
  });

  Future<void> open(WidgetTester t, {File? photo}) async {
    await t.pumpWidget(
      MaterialApp(
        theme: logTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                Board(work, photo, (m, add) {
                  if (add) {
                    work.marks.add(m);
                  } else {
                    work.marks[work.marks.indexWhere((e) => e.id == m.id)] = m;
                  }
                  writes++;
                }, inspected.add),
                const SizedBox(height: 700),
              ],
            ),
          ),
        ),
      ),
    );
    if (photo != null) await waitForImage(t);
    await t.pumpAndSettle();
  }

  testWidgets('Consecutive taps, press to edit, hold and drag save just once', (t) async {
    await open(t);
    final p = t.getCenter(viewer);
    await t.tapAt(p);
    await t.tapAt(p + const Offset(50, 0));
    await t.tapAt(p + const Offset(0, 40));
    await t.pumpAndSettle();
    expect(writes, 3);
    expect(work.marks.length, 3);
    expect(inspected, isEmpty);
    final first = work.marks.first;
    await t.longPressAt(p);
    await t.pumpAndSettle();
    expect(inspected, [first]);
    final gesture = await t.startGesture(p);
    await t.pump(const Duration(milliseconds: 800));
    await gesture.moveBy(const Offset(18, 12));
    await t.pump();
    expect(find.byType(PointLoupe), findsOneWidget);
    expect(writes, 3);
    await gesture.moveBy(const Offset(12, 10));
    await gesture.up();
    await t.pumpAndSettle();
    expect(writes, 4);
    expect(inspected, [first]);
    expect(work.marks.first.id, first.id);
    expect(work.marks.first.x, closeTo(30 * 550 / t.getSize(viewer).width, .01));
    expect(work.marks.first.y, closeTo(22 * 550 / t.getSize(viewer).height, .01));
    expect(find.byType(PointLoupe), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Dragging at zoom, cancelling and scrolling do not create extra points', (t) async {
    await open(t);
    final p = t.getCenter(viewer);
    await t.tapAt(p);
    await t.tap(find.byTooltip('Inzoomen'));
    await t.pumpAndSettle();
    expect(find.text('200%'), findsOneWidget);
    final gesture = await t.startGesture(p);
    await gesture.moveBy(const Offset(0, 32));
    await gesture.cancel();
    await t.pumpAndSettle();
    expect(work.marks.single.y, 0);
    expect(writes, 1);
    await t.dragFrom(p, const Offset(0, 54));
    await t.pumpAndSettle();
    expect(work.marks.single.y, closeTo(54 * 550 / 2 / t.getSize(viewer).height, .01));
    expect(writes, 2);
    await t.tap(find.byTooltip('Volledige kaart'));
    await t.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    await t.dragFrom(p + const Offset(65, 0), const Offset(0, -95));
    await t.pumpAndSettle();
    expect(t.getCenter(viewer).dy, lessThan(p.dy));
    expect(writes, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('Two fingers starting on a point never confirm, add or move one', (t) async {
    await open(t);
    final p = t.getCenter(viewer);
    await t.tapAt(p);
    await t.pumpAndSettle();
    final a = await t.startGesture(p);
    final b = await t.startGesture(p + const Offset(45, 0));
    await t.pump();
    await a.moveBy(const Offset(-35, 0));
    await t.pump();
    await b.moveBy(const Offset(45, 0));
    await t.pump();
    // The parent scroll view and the pinch recognizer have now resolved
    // the gesture. Continue spreading after the recognition threshold.
    await a.moveBy(const Offset(-25, 0));
    await b.moveBy(const Offset(25, 0));
    await t.pump();
    await a.up();
    await b.up();
    await t.pumpAndSettle();
    expect(writes, 1);
    expect(inspected, isEmpty);
    expect(work.marks.single.x, 0);
    expect(t.state<BoardState>(find.byType(Board)).view.value.storage[0], greaterThan(1));
  });

  testWidgets('Close marks can be selected independently. Dot size affects display only', (
    t,
  ) async {
    await open(t);
    final p = t.getCenter(viewer);
    await t.tapAt(p);
    await t.pumpAndSettle();
    await t.tap(find.text('Punt'));
    await t.pumpAndSettle();
    await t.tapAt(p + const Offset(3, 0));
    await t.tap(find.text('Stop'));
    await t.pumpAndSettle();
    expect(work.marks.length, 2);
    final before = work.json();
    await t.tapAt(p);
    await t.pumpAndSettle();
    expect(find.text('Welk punt?'), findsOneWidget);
    await t.tap(find.text('Markering 2'));
    await t.pumpAndSettle();
    expect(inspected.single.id, work.marks.last.id);
    expect(find.text('600%'), findsOneWidget);
    await t.tapAt(p);
    await t.pumpAndSettle();
    expect(inspected.last.id, work.marks.first.id);
    await t.tap(find.byTooltip('Lagen en puntgrootte'));
    await t.pumpAndSettle();
    await t.tap(find.text('L'));
    await t.tap(find.byTooltip('Sluiten'));
    await t.pumpAndSettle();
    final diagram = t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<Diagram>()
        .single;
    expect(diagram.radius, 13);
    expect(work.json(), before);
    expect(writes, 2);
  });

  testWidgets('Partial overlays extend beyond an inset image and have no seams along the edge', (
    t,
  ) async {
    work.photo = 'synthetic';
    work.anchor = {
      'method': 'cirkel',
      'matrix': [120.0, 0.0, -60.0, 0.0, 120.0, -60.0, 0.0, 0.0, 1.0],
    };
    final transform = Matrix4.identity()
      ..translateByDouble(60, 60, 0, 1)
      ..scaleByDouble(.5, .5, .5, 1);
    Future<int> opacity(int x, int y, {int? from}) async {
      final recorder = ui.PictureRecorder();
      Diagram(
        work,
        transform: transform,
        scale: .5,
        outerValue: from,
      ).paint(Canvas(recorder), const Size.square(240));
      final picture = recorder.endRecording();
      return (await t.runAsync(() async {
        final image = await picture.toImage(240, 240);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final alpha = data!.getUint8((y * 240 + x) * 4 + 3);
        image.dispose();
        picture.dispose();
        return alpha;
      }))!;
    }

    // The photo spans [60..180]. The 75 mm arc extends beyond its right edge.
    expect(await opacity(195, 120), greaterThan(0));
    expect(await opacity(195, 120, from: 9), 0);
    expect(await opacity(169, 120, from: 9), greaterThan(0));
    expect(await opacity(180, 120), 0);
    expect(await opacity(60, 120), 0);
  });

  testWidgets('Photo without anchors accepts corrections, four corners stay editable', (t) async {
    // Local raster fixture. Loading an asset also avoids locking an ephemeral
    // file on Windows while the Flutter engine still owns pixel data.
    final photo = File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png');
    work = Work(Spec(), photo: 'synthetic');
    await open(t, photo: photo);
    final p = t.getCenter(viewer);
    await t.tapAt(p);
    await t.pumpAndSettle();
    expect(work.marks.single.sourceX, closeTo(.5, .001));
    await t.dragFrom(p, const Offset(36, 0));
    await t.pumpAndSettle();
    expect(work.marks.single.sourceX, greaterThan(.5));
    expect(work.marks.single.x, 0);
    expect(writes, 2);
    work.spec.rule = Rule.precision;
    await t.pumpWidget(
      MaterialApp(theme: logTheme(Brightness.light), home: AlignmentScreen(photo, work)),
    );
    await waitForImage(t);
    await t.pumpAndSettle();
    final bounds = t.getRect(viewer);
    final corners = [
      bounds.topLeft + const Offset(40, 40),
      bounds.topRight + const Offset(-50, 30),
      bounds.bottomRight - const Offset(40, 30),
      bounds.bottomLeft + const Offset(30, -40),
    ];
    for (final corner in corners) {
      await t.tapAt(corner);
      await t.pumpAndSettle();
    }
    Diagram current() => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<Diagram>()
        .single;
    final before = current().work.anchor!['corners'][0]['x'];
    await t.dragFrom(corners.first, const Offset(28, 15));
    await t.pumpAndSettle();
    final corrected = current().work;
    expect(corrected.aligned, isTrue);
    expect(corrected.anchor!['corners'][0]['x'] - before, closeTo(28 / bounds.width, .005));
    expect(t.takeException(), isNull);
  });

  test('Unaligned photos preserve normalized source positions even without a profile', () {
    for (final rule in [Rule.unknown, Rule.precision, Rule.br50]) {
      final unscaled = Work(Spec(rule: rule), photo: 'test');
      final coord = Coordinates(unscaled, const Size(600, 400));
      final m = Mark();
      expect(coord.place(m, const Offset(150, 300)), isTrue);
      expect(m.sourceX, .25);
      expect(m.sourceY, .75);
      expect(m.bull, isNull);
      expect(m.x, 0);
      expect(m.y, 0);
      expect(Coordinates(unscaled, const Size(300, 200)).position(m), const Offset(75, 150));
      expect(coord.place(m, const Offset(-1, 30)), isFalse);
      expect(m.sourceX, .25);
    }
  });

  test('Part of a card can extend beyond image. Positions remain bounded by the photo', () {
    work.photo = 'synthetic';
    work.anchor = {
      'method': 'cirkel',
      'matrix': [120.0, 0.0, -60.0, 0.0, 90.0, -45.0, 0.0, 0.0, 1.0],
    };
    final coordinate = Coordinates(work, const Size(400, 300));
    final m = Mark();
    expect(coordinate.place(m, const Offset(80, 90)), isTrue);
    expect(m.x, -36);
    expect(m.y, -18);
    expect(m.sourceX, .2);
    expect(m.sourceY, .3);
    expect(coordinate.image(130, 0).dx, greaterThan(400));
    expect(coordinate.place(m, const Offset(405, 120)), isFalse);
    expect(m.x, -36);
  });
}
