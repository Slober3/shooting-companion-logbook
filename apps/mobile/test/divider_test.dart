import 'dart:io';

import 'package:shooting_companion_logbook/ui/quick_preferences.dart';

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/ui/common.dart';
import 'package:shooting_companion_logbook/ui/review.dart';
import 'package:shooting_companion_logbook/ui/review/entry.dart';

Finder _field(String label) => find.byWidgetPredicate((w) => w is Field && w.label == label);

Finder _section(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(ExpansionTile));

// Inspect the painted material, including any per-tile overrides of the theme.
void _checkEdges(WidgetTester t, String label) {
  final wrappers = find.descendant(of: _section(label), matching: find.byType(Material));
  final shape = t.widget<Material>(wrappers.first).shape;
  expect(shape, isA<Border>(), reason: label);
  final border = shape! as Border;
  expect(border.top.style, BorderStyle.none, reason: label);
  expect(border.bottom.style, BorderStyle.none, reason: label);
}

Future<void> _checkFieldGaps(WidgetTester t, Finder frame, Color background) async {
  expect(find.text('Verwacht aantal'), findsNothing);
  final expected = t.getRect(find.byType(DistanceInput));
  final discipline = t.getRect(_field('Discipline'));
  final note = t.getRect(_field('Notitie bij kaart'));
  final end = t.getBottomLeft(_section('Kaartgegevens en notitie')).dy;
  expect(discipline.top - expected.bottom, greaterThanOrEqualTo(8));
  expect(note.top - discipline.bottom, greaterThanOrEqualTo(8));
  expect(end - note.bottom, greaterThanOrEqualTo(8));

  // Sample the phone after scrolling. A stray painted divider can be visible
  // even when the fields have enough layout space and no explicit Divider.
  final boundary = t.renderObject<RenderRepaintBoundary>(frame);
  final origin = t.getTopLeft(frame);
  final rows = [
    for (final y in [(discipline.bottom + note.top) / 2, end - 1]) (y - origin.dy).floor(),
  ];
  final streaks = await t.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final rgb = background.toARGB32() & 0xffffff;
      return [
        for (final y in rows)
          for (var x = 30; x < image.width - 30; x += 10)
            if (rgba.getUint32((y * image.width + x) * 4) >> 8 != rgb) (x, y),
      ];
    } finally {
      image.dispose();
    }
  });
  expect(streaks, isEmpty, reason: 'Extra lijn onder Discipline of onder de kaartgegevens');
}

void main() {
  late Directory folder;
  late Logbook book;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('divider-');
    book = Logbook(folder, background: false);
    await book.initialize();
  });
  tearDown(() async {
    await book.close();
    await folder.delete(recursive: true);
  });

  for (final style in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('No editor dividers after opening and closing panels, $style at ${scale}x', (
        t,
      ) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 760);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final visit = Visit();
        final work = Work(Spec(), manual: true, total: '83', maximum: '100');
        final card = Sheet(visit.id, work);
        book.data.visits[visit.id] = visit;
        book.data.cards[card.id] = card;
        final theme = logTheme(style);
        final frameKey = UniqueKey();
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            locale: const Locale('nl'),
            supportedLocales: const [Locale('nl')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: RepaintBoundary(key: frameKey, child: ReviewScreen(book, card)),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byType(TotalForm), findsOneWidget);

        Future<void> toggle(String label) async {
          final header = find.text(label);
          await t.ensureVisible(header);
          await t.pumpAndSettle();
          await t.tap(header);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          _checkEdges(t, label);
        }

        const counts = 'Scoredetails', details = 'Kaartgegevens en notitie';
        _checkEdges(t, counts);
        _checkEdges(t, details);
        await toggle(counts);
        expect(_field('X-count'), findsOneWidget);
        expect(
          t.getBottomLeft(_section(counts)).dy - t.getBottomLeft(_field('X-count')).dy,
          greaterThanOrEqualTo(8),
        );
        await toggle(counts);
        expect(_field('X-count'), findsNothing);
        await toggle(details);
        await t.ensureVisible(_field('Notitie bij kaart'));
        await t.pumpAndSettle();
        await _checkFieldGaps(t, find.byKey(frameKey), theme.scaffoldBackgroundColor);
        await toggle(details);
        expect(_field('Discipline'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  }
}
