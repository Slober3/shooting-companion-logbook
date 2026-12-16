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
    queue = ProcessingQueue(
      book,
      analyzer: fake,
      probe: (_) async => {'profile': 'precision', 'flags': []},
    );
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
  test('Opt-out and unknown paper type do not start a job', () async {
    await book.setPref('experimental', false);
    await queue.intake(sheet);
    await queue.idle;
    await queue.schedule(sheet);
    expect(sheet.job, isNull);
    await book.setPref('experimental', true);
    sheet.work.spec.rule = Rule.unknown;
    await queue.schedule(sheet);
    expect(sheet.job, isNull);
    expect(fake.running.isCompleted, isFalse);
  });

  test('With no analysis preference, resume keeps the photo and skips pending checks', () async {
    await book.setPref('experimental', null);
    sheet.inspecting = true;
    await book.save(sheet, edited: false);
    await queue.resume();
    await queue.idle;
    await book.load();
    final stored = book.cards.single;
    expect(stored.inspecting, isFalse);
    expect(stored.printChecks, isEmpty);
    expect(stored.attempts, isEmpty);
    expect(stored.work.photo, sheet.work.photo);
    expect(await book.media(stored.work.photo!).exists(), isTrue);
  });

  test('Turning off the experiment prevents a late failed attempt from raising an alert', () async {
    fake.fail = true;
    await queue.schedule(sheet);
    await fake.running.future;
    await book.setPref('experimental', false);
    fake.finish.complete();
    await queue.idle;
    expect(sheet.attempts, isEmpty);
    expect(sheet.job, isNull);
    expect(sheet.work.status, PhotoState.waiting);
  });

  test('Fresh photo can receive a suggestion without automatic confirmation', () async {
    final spec = sheet.work.spec;
    spec
      ..measure = ''
      ..rule = Rule.unknown;
    fake.finish.complete();
    await queue.intake(sheet);
    await queue.idle;
    expect(sheet.work.spec.rule, Rule.precision);
    expect(sheet.work.spec.measure, '');
    expect(sheet.work.log.any((e) => e['action'] == 'kaarttype voorgesteld'), isTrue);
    expect(sheet.work.marks.single.choice, Choice.proposed);
    expect(sheet.active, isNull);
    await book.load();
    expect(book.cards.single.work.spec.rule, Rule.precision);
    expect(book.cards.single.active, isNull);
  });

  test('A different selected paper profile is never replaced by a suggestion', () async {
    sheet.work.spec.rule = Rule.rapid;
    fake.finish.complete();
    await queue.intake(sheet);
    await queue.idle;
    expect(sheet.work.spec.rule, Rule.rapid);
    expect(sheet.attempts, isEmpty);
    expect(fake.running.isCompleted, isFalse);
  });

  test('Mixed input needs a deliberate scan and keeps its measurement choice', () async {
    sheet.work.spec.measure = Spec.mixed;
    fake.finish.complete();
    await queue.intake(sheet);
    await queue.idle;
    expect(sheet.attempts, isEmpty);
    expect(fake.running.isCompleted, isFalse);
    await queue.schedule(sheet);
    await queue.idle;
    expect(sheet.attempts.single.proposal?.total, 10);
    expect(sheet.work.spec.measure, Spec.mixed);
    expect(sheet.active, isNull);
  });

  test('An edit made during the print check preempts suggestions', () async {
    final gate = Completer<Json>();
    queue = ProcessingQueue(book, analyzer: fake, probe: (_) => gate.future);
    sheet.work.spec.rule = Rule.unknown;
    fake.finish.complete();
    await queue.intake(sheet);
    sheet.work.spec.distance = '25';
    await book.save(sheet);
    gate.complete({'profile': 'precision', 'flags': []});
    await queue.idle;
    expect(sheet.work.spec.rule, Rule.unknown);
    expect(sheet.work.spec.distance, '25');
    expect(sheet.attempts, isEmpty);
    expect(sheet.printChecks, hasLength(1));
  });
}
