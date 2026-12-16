import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shooting_companion_logbook/detection/analysis.dart';
import 'package:shooting_companion_logbook/ui/board.dart';
import 'package:shooting_companion_logbook/ui/common.dart';
import 'package:shooting_companion_logbook/ui/partial_alignment.dart';

import '../test_support/fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Crops: Precision review via OpenCV, Rapid Fire keeps manual positions only', (
    t,
  ) async {
    final folder = await (await getApplicationSupportDirectory()).createTemp('partial-qa-');
    var book = Logbook(folder);
    try {
      await book.initialize();
      await book.setPref('experimental', true);
      final v = await book.newVisit();
      final queue = ProcessingQueue.of(book);
      for (final rule in [Rule.precision, Rule.rapid]) {
        v.defaults = Spec(rule: rule, measure: Spec.mixed);
        await book.saveVisit(v);
        final paper = await fixture(folder, rule);
        // Keep only an off-centre 410 × 312 mm rectangle. No paper edge survives.
        final crop = im.copyCrop(
          im.decodePng(await paper.readAsBytes())!,
          x: 428,
          y: 588,
          width: 1640,
          height: 1248,
        );
        final input = await File(path.join(folder.path, 'cut-${rule.key}.png'))
            .writeAsBytes(im.encodePng(crop, level: 1));
        final store = PhotoStore(book);
        final photo = await store.stage(input);
        final sheet = await book.attach(v, photo);
        await queue.intake(sheet);
        await queue.idle;
        expect(sheet.attempts, isEmpty, reason: 'No implicit analysis of imported mixed photos');
        final display = await store.prepare(photo.hash);
        Json? result;
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: FilledButton(
                  onPressed: () async {
                    result = await showPage<Json>(ctx, PartialAlignmentScreen(display, sheet.work));
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Open'));
        await t.pumpAndSettle();
        final image = find.byKey(const ValueKey('partial-photo'));
        expect(image, findsOneWidget);
        Future<void> tap(double x, double y) async {
          final r = t.getRect(image);
          await t.tapAt(r.topLeft + Offset(x / 1640 * r.width, y / 1248 * r.height));
          await t.pumpAndSettle();
        }

        // Only visible scale references. No candidate coordinates or totals supplied.
        final radius = rule.key == 'precision' ? 400.0 : 360.0;
        await tap(760, 600);
        await tap(760 + radius, 600);
        await tap(760, 600 + radius);
        if (rule.key == 'rapid') {
          await t.tap(find.text('Schuin'));
          await t.pumpAndSettle();
          await tap(760 - radius, 600);
          await tap(760, 600 - radius);
        }
        await t.tap(find.byTooltip('Ringen groter'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Ongedaan maken'));
        await t.pumpAndSettle();
        final r = t.getRect(image);
        final east = r.topLeft + Offset((760 + radius) / 1640 * r.width, 600 / 1248 * r.height);
        // Moving only along an axis may still admit a valid perspective.
        // Displace across the axis as well to violate the independent centre.
        await t.dragFrom(east, Offset(.08 * r.width, .11 * r.width));
        await t.pumpAndSettle();
        final confirm = find.ancestor(
          of: find.text('Ringen kloppen'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        );
        expect(t.widget<FilledButton>(confirm).onPressed, isNull);
        await t.tap(find.byTooltip('Ongedaan maken'));
        await t.pumpAndSettle();
        expect(
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter is Diagram),
          findsOneWidget,
        );
        await t.tap(find.text('Ringen kloppen'));
        await t.pumpAndSettle();
        expect(result, isNotNull);
        expect(result!['version'], rule.key == 'rapid' ? 2 : 1);
        alignWork(sheet.work, result!);
        await book.save(sheet);
        await queue.schedule(sheet);
        await queue.idle;
        if (rule.key == 'rapid') {
          expect(sheet.attempts, isEmpty);
          expect(sheet.job, isNull);
          expect(sheet.work.marks, isEmpty);
          expect(sheet.active, isNull);
          final mark = Mark();
          expect(
            Coordinates(sheet.work, const Size(1640, 1248)).place(mark, const Offset(912, 664)),
            isTrue,
          );
          expect(mark.x, closeTo(38, 2));
          expect(mark.y, closeTo(16, 2));
          sheet.work.marks.add(mark);
          sheet.work.refresh();
          await book.save(sheet);
          final manual = await book.confirmCard(sheet, generation: sheet.generation);
          expect(manual.outcome.total, 10);
          expect(manual.outcome.maximum, 10);
          continue;
        }
        final attempt = sheet.attempts.single;
        // ignore: avoid_print
        print(
          'PARTIAL ${rule.key} count=${attempt.marks.length} error=${attempt.failure} proposal=${attempt.proposal}',
        );
        expect(attempt.failure, isNull);
        expect(attempt.anchor?['method'], 'cirkel');
        expect(attempt.marks, hasLength(1));
        final point = sheet.work.marks.single;
        expect(point.x, closeTo(38, 2));
        expect(point.y, closeTo(16, 2));
        expect(sheet.active, isNull);
        point.choice = Choice.checked;
        sheet.work.refresh();
        await book.save(sheet);
        final rev = await book.confirmCard(sheet, generation: sheet.generation);
        expect(rev.outcome.total, rule.key == 'precision' ? 9 : 10);
        expect(rev.outcome.maximum, 10);
      }
      await book.close();
      book = Logbook(folder);
      await book.initialize();
      expect(book.cards, hasLength(2));
      for (final sheet in book.cards) {
        expect(sheet.work.aligned, isTrue);
        expect(sheet.work.partial, isTrue);
        expect(sheet.active!.work.partial, isTrue);
      }
    } finally {
      await book.close();
      await folder.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}
