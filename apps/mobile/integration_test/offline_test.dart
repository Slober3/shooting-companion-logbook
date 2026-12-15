import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import '../test_support/fixture.dart';

import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/detection/analysis.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_logbook/backup/archive.dart';
import 'package:shooting_companion_logbook/media/photos.dart';
import 'package:shooting_companion_vision_ffi/vision_ffi.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android offline via OpenCV, checks, versioned scores, backup and restart', (
    tester,
  ) async {
    final folder = await (await getApplicationSupportDirectory()).createTemp('offline-qa-');
    final caps = await VisionFfiAnalyzer().capabilities();
    expect(caps.available, isTrue);
    expect(caps.hasOpenCv, isTrue);
    expect(caps.abiVersion, 3);
    var book = Logbook(folder);
    try {
      await book.initialize();
      await book.setPref('experimental', true);
      final v = await book.newVisit();
      final errors = <String>[];
      final queue = ProcessingQueue.of(book);
      final files = <String, File>{};
      for (final rule in Rule.builtIn) {
        v.defaults = Spec(rule: rule, measure: '.22 LR', distance: '15');
        await book.saveVisit(v);
        for (final blank in [false, true]) {
          final input = await fixture(folder, rule, blank: blank);
          final photo = await PhotoStore(book).stage(input);
          final sheet = await book.attach(v, photo);
          final watch = Stopwatch()..start();
          await queue.intake(sheet);
          await queue.idle;
          expect(sheet.printChecks, hasLength(1));
          expect(
            sheet.paperInfo?['profile'],
            rule.key,
            reason: 'Print-only queue with reduced resolution',
          );
          expect(sheet.attempts, hasLength(1));
          expect(sheet.active, isNull);
          final t = sheet.attempts.single;
          final source = await PhotoStore(book).prepare(photo.hash);
          final printCheck = sheet.paperInfo!;
          // ignore: avoid_print
          print('PAPER ${rule.key} blank=$blank suggestion=$printCheck');
          if (printCheck['profile'] != rule.key) {
            errors.add('Print suggestion for ${rule.key} (blank=$blank)');
          }
          if (!blank) files[rule.key] = source;
          final expected = blank
              ? 0
              : rule.isBr
              ? 35
              : 1;
          final centers = blank
              ? <(double, double)>[]
              : rule.isBr
              ? [for (final b in rule.target!.bulls) (b.centerXMm, b.centerYMm)]
              : [(38.0, 16.0)];
          final remaining = t.marks.toList();
          final deviations = <double>[];
          for (final center in centers) {
            double distance(Mark m) =>
                math.sqrt(math.pow(m.x - center.$1, 2) + math.pow(m.y - center.$2, 2));
            if (remaining.isEmpty) break;
            remaining.sort((a, b) => distance(a).compareTo(distance(b)));
            if (distance(remaining.first) <= 2.0) {
              deviations.add(distance(remaining.removeAt(0)));
            } else {
              // ignore: avoid_print
              print(
                'QA deviation $center nearest ${remaining.first.x} ${remaining.first.y} ${remaining.first.id}',
              );
            }
          }
          if (remaining.isNotEmpty) {
            // ignore: avoid_print
            print('QA other ${remaining.take(8).map((m) => [m.id, m.x, m.y])}');
          }
          // ignore: avoid_print
          print(
            'FIXTURE ${rule.key} blank=$blank aligned=${sheet.work.aligned} expected=$expected found=${t.marks.length} matched2mm=${deviations.length} maxError=${deviations.isEmpty ? null : deviations.reduce(math.max)} issues=${t.issues} failure=${t.failure} fullMs=${watch.elapsedMilliseconds} preview=${t.proposal}',
          );
          if (!sheet.work.aligned || t.failure != null || t.anchor?['method'] != 'automatisch') {
            errors.add('${rule.key}: automatic registration failed (blank=$blank)');
            continue;
          }
          if (t.marks.length != expected || deviations.length != expected) {
            errors.add('${rule.key}: unexpected results (blank=$blank)');
            continue;
          }
          if (blank) {
            expect(calculateScore(sheet.work), isNull);
            continue;
          }
          if (rule.isBr) {
            expect(sheet.work.marks.where((m) => m.reason == 'Proefroos'), hasLength(10));
            expect(sheet.work.marks.map((m) => m.id).toSet().length, 35);
            // These synthetic centres are clear of both value and X limits.
            // Printed line contact alone used to block all 25 squares.
            final blocked = sheet.work.pending;
            // ignore: avoid_print
            print('BR50 open=${blocked.length} reasons=${blocked.map((m) => m.reason).toSet()}');
            expect(blocked, isEmpty);
            expect(t.proposal?.total, 250);
            expect(t.proposal?.x, 25);
          }
          // Synthetic operator only confirms existing proposals, with no
          // insertion or repositioning of missed marks.
          for (final m in sheet.work.marks) {
            if (m.choice != Choice.excluded) m.choice = Choice.checked;
          }
          sheet.work.refresh();
          await book.save(sheet);
          final r = await book.confirmCard(sheet, generation: sheet.generation);
          expect(r.outcome.maximum, rule.isBr ? 250 : 10);
          expect(
            r.outcome.total,
            rule.isBr
                ? 250
                : rule.key == 'precision'
                ? 9
                : 10,
          );
        }
      }
      final wrong = await LocalAnalyzer().analyzePhoto(
        newId(),
        Work(
          Spec(rule: Rule.rapid, measure: '.22 LR'),
          photo: 'wrong',
        ),
        files['precision']!,
      );
      expect(wrong.failure, isNotNull, reason: 'VIS-15');
      expect(wrong.proposal, isNull);
      final prior = book.cards.length;
      final data = await book.snapshot();
      final archive = File(p.join(folder.path, 'dummy.sclog'));
      await Backup(book).create(archive, 'local-test-password');
      final checked = await Backup(book).inspectBackup(archive, 'local-test-password');
      await book.addManual(v);
      await Backup(book).restoreBackup(checked, confirmed: true);
      await book.close();
      book = Logbook(folder);
      await book.initialize();
      expect(book.cards.length, prior);
      expect(book.data.json(), data);
      expect(errors, isEmpty, reason: errors.join(', '));
    } finally {
      await book.close();
      await folder.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}
