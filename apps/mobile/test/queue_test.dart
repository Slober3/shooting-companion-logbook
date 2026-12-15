import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:path/path.dart' as path;
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/detection/analysis.dart';
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/media/photos.dart';
import 'package:shooting_companion_photo_geometry/photo_geometry.dart' as g;

class Fake implements Analyzer {
  final running = Completer<void>();
  final finish = Completer<void>();
  bool fail = false;
  int active = 0, peak = 0;
  @override
  Future<Attempt> analyzePhoto(String id, Work w, File image) async {
    active++;
    if (active > peak) peak = active;
    if (!running.isCompleted) running.complete();
    await finish.future;
    active--;
    if (fail) throw const FormatException('Corrupte afbeelding');
    return Attempt(
      id: id,
      at: now(),
      photo: w.photo!,
      spec: w.spec,
      elapsed: 1,
      engine: 'fixture',
      issues: [],
      marks: [Mark(source: 'OpenCV', choice: Choice.proposed)],
      proposal: const Outcome(10, 10, 1, 1),
      anchor: manualAlignment(w, const [
        g.NormalizedPoint(0, 0),
        g.NormalizedPoint(1, 0),
        g.NormalizedPoint(1, 1),
        g.NormalizedPoint(0, 1),
      ]),
    );
  }
}

void main() {
  late Directory dir;
  late Logbook book;
  late Sheet sheet;
  late ProcessingQueue queue;
  late Fake fake;
  Future<void> start() async {
    book = Logbook(dir, background: false);
    await book.initialize();
    fake = Fake();
    queue = ProcessingQueue(book, analyzer: fake);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('queue');
    await start();
    await book.setPref('experimental', true);
    final v = await book.newVisit();
    v.defaults = Spec(rule: Rule.precision, measure: '.22 LR', distance: '15');
    await book.saveVisit(v);
    final file = await File(path.join(dir.path, 'source.png'))
        .writeAsBytes(im.encodePng(im.Image(width: 128, height: 128)));
    final photo = await PhotoStore(book).stage(file);
    sheet = await book.attach(v, photo);
  });
  tearDown(() async {
    await book.close();
    await dir.delete(recursive: true);
  });
  test('REV-05 stale completion keeps edit and original proposal', () async {
    await queue.schedule(sheet);
    await fake.running.future;
    sheet.work
      ..manual = true
      ..total = '8'
      ..maximum = '10';
    await book.save(sheet);
    fake.finish.complete();
    await queue.idle;
    expect(sheet.work.manual, isTrue);
    expect(sheet.attempts.single.proposal!.total, 10);
    expect(sheet.work.marks, isEmpty);
    await book.confirmCard(sheet, generation: sheet.generation);
    expect(sheet.active!.outcome.total, 8);
  });
  test('failed attempt followed by success survives reopen', () async {
    fake.fail = true;
    fake.finish.complete();
    await queue.schedule(sheet);
    await queue.idle;
    expect(sheet.work.status, PhotoState.blocked);
    fake.fail = false;
    await queue.schedule(sheet);
    await queue.idle;
    expect(sheet.work.marks, hasLength(1));
    expect(sheet.work.aligned, isTrue);
    expect(sheet.active, isNull);
    await book.close();
    await start();
    sheet = book.cards.single;
    expect(sheet.attempts, hasLength(2));
    expect(sheet.attempts.first.failure, isNotNull);
    expect(sheet.attempts.last.proposal!.total, 10);
    await book.confirmCard(sheet, generation: sheet.generation);
    expect(sheet.work.status, PhotoState.checked);
    expect(sheet.attempts.last.marks.single.choice, Choice.proposed);
  });
  test('interrupted jobs resume once, processing stays serial', () async {
    final second = await book.attach(
      book.visits.first,
      book.data.photos.values.first,
      allowDuplicate: true,
    );
    for (final c in [sheet, second]) {
      c.job = newId();
      await book.save(c, edited: false);
    }
    await book.close();
    await start();
    fake.finish.complete();
    await queue.resume();
    await queue.idle;
    expect(fake.peak, 1);
    expect(book.cards.every((c) => c.job == null && c.attempts.length == 1), isTrue);
  });
  test('different profile and opt-out do not start a job', () async {
    await book.setPref('experimental', false);
    await queue.schedule(sheet);
    expect(sheet.job, isNull);
    await book.setPref('experimental', true);
    sheet.work.spec.measure = '';
    await queue.schedule(sheet);
    expect(sheet.job, isNull);
    expect(fake.running.isCompleted, isFalse);
  });
}
