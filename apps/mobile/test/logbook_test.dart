import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:path/path.dart' as path;
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/media/photos.dart';

void main() {
  late Directory dir;
  late Logbook book;
  late Visit visit;
  Future<void> open() async {
    book = Logbook(dir, background: false);
    await book.initialize();
  }

  Future<void> restart() async {
    await book.close();
    await open();
    visit = book.visits.single;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('logbook');
    await open();
    visit = await book.newVisit();
  });
  tearDown(() async {
    await book.close();
    await dir.delete(recursive: true);
  });
  Future<String> fixture(int i) async {
    final pic = im.Image(width: 160, height: 120);
    im.fill(pic, color: im.ColorRgb8(i, 20, 110));
    return (await File(path.join(dir.path, '$i.png')).writeAsBytes(im.encodePng(pic))).path;
  }

  test('LOG-01 DRF-01 unknowns and unfinished input survive', () async {
    final c = await book.addManual(visit);
    c.work.total = '87';
    await book.save(c);
    await restart();
    final card = book.cards.single;
    expect(card.work.total, '87');
    expect(card.active, isNull);
    expect(card.work.spec.meters, isNull);
    expect(card.work.spec.rule.known, isFalse);
  });
  test('LOG-04 reject stale changes, undo edits, replace confirmed result once', () async {
    final c = await book.addManual(visit);
    c.work
      ..total = '8'
      ..maximum = '10';
    await book.confirmCard(c, generation: 0);
    c.work.total = '9';
    await book.save(c);
    expect(c.active!.outcome.total, 8);
    await expectLater(book.confirmCard(c, generation: 0), throwsFormatException);
    c.discard();
    await book.save(c, edited: false);
    expect(c.work.total, '8');
    c.work.total = '10';
    await book.save(c);
    await book.confirmCard(c, generation: c.generation);
    await book.confirmCard(c, generation: c.generation);
    await restart();
    expect(book.cards.single.revisions, hasLength(2));
    expect(book.cards.single.active!.outcome.total, 10);
    expect(book.cards.single.revisions.first.outcome.total, 8);
  });
  test('IMG-01 IMG-02 IMG-03 LOG-02 10 images, broken and duplicate', () async {
    final input = Intake(book);
    final files = [for (int i = 1; i <= 10; i++) await fixture(i)];
    final invalid = await File(path.join(dir.path, 'oops')).writeAsString('oops');
    await input.start(visit);
    var duplicateChecks = 0;
    final errors = await input.importPhotos(
      [files[0], invalid.path, ...files],
      duplicate: (s) async {
        duplicateChecks++;
        return false;
      },
    );
    expect(errors, hasLength(1));
    expect(duplicateChecks, 1);
    expect(book.cards, hasLength(10));
    await restart();
    expect(book.cards.map((c) => c.id).toSet(), hasLength(10));
    expect(book.data.photos, hasLength(10));
    for (final c in book.cards) {
      expect(await fileDigest(book.media(c.work.photo!)), c.work.photo);
      expect(book.media(c.work.photo!, thumbnail: true).existsSync(), isTrue);
    }
    await book.delete(visit);
    await restartEmpty(book);
    expect(book.data.photos, isEmpty);
  });
  test('DRF-02 IMG-05 pending picker batch resumes after five cards', () async {
    final input = Intake(book);
    final files = [for (int i = 1; i <= 6; i++) await fixture(i)];
    await input.start(visit);
    await input.importPhotos(files.sublist(0, 5), duplicate: (_) async => false);
    await input.start(visit);
    await book.setPref('input', {...input.pending!, 'paths': files, 'index': 5});
    final c = book.cards.first;
    c.work.marks.add(Mark(choice: Choice.pending, reason: 'Overlap'));
    c.work.refresh();
    await book.save(c);
    await restart();
    expect(book.cards, hasLength(5));
    expect(book.cards.first.work.unresolved, isTrue);
    expect(await Intake(book).resume(duplicate: (_) async => false), isEmpty);
    expect(book.cards, hasLength(6));
    expect(book.prefs['input'], isNull);
  });
  test('IMG-04 EXIF orientation preserves source bytes', () async {
    final pic = im.Image(width: 160, height: 120);
    pic.exif.imageIfd.orientation = 6;
    final source = await File(path.join(dir.path, 'orientation.jpg'))
        .writeAsBytes(im.encodeJpg(pic));
    final photo = await PhotoStore(book).stage(source);
    expect(photo.hash, await fileDigest(source));
    expect(photo.orientation, 6);
    expect(photo.width, 120);
    expect(photo.height, 160);
    expect(await book.media(photo.hash).readAsBytes(), await source.readAsBytes());
  });
  test('LOG-05 retain shared photo after deleting first card', () async {
    final f = await PhotoStore(book).stage(File(await fixture(1)));
    final c = await book.attach(visit, f);
    final copy = await book.attach(visit, f, allowDuplicate: true);
    await book.delete(visit, only: c);
    expect(book.cards.single, copy);
    expect(await book.media(f.hash).exists(), isTrue);
  });
  test('REV-02 REV-03 REV-04 unresolved stays unresolved with a manual result', () async {
    final f = await PhotoStore(book).stage(File(await fixture(1)));
    final c = await book.attach(visit, f);
    c.work.spec.expected = '20';
    c.work.marks.add(Mark(choice: Choice.pending, reason: 'Overlap'));
    c.work.refresh();
    expect(expectedWarning(c.work), isNotNull);
    await expectLater(book.confirmCard(c, generation: c.generation), throwsFormatException);
    c.work
      ..manual = true
      ..total = '88'
      ..maximum = '100';
    await book.confirmCard(c, generation: c.generation);
    await restart();
    expect(book.cards.single.active!.outcome.total, 88);
    expect(book.cards.single.work.pending, hasLength(1));
    expect(book.cards.single.open, isTrue);
    expect(book.cards.single.work.marks.single.count, 1);
  });
  test('VIS-13 a visible mark with an expected count of two stays a single proposal', () {
    final w = Work(
      Spec(rule: Rule.precision, measure: '.22 LR', expected: '2'),
      marks: [Mark(choice: Choice.proposed)],
    );
    expect(expectedWarning(w), isNotNull);
    expect(calculateScore(w)?.maximum, 10);
    w.marks.single.choice = Choice.pending;
    expect(calculateScore(w), isNull);
    expect(() => reviewed(w), throwsFormatException);
    expect(w.marks.single.count, 1);
    expect(w.marks.single.miss, isFalse);
  });
  test('VIS-18 use score and X limits for each BR50 cell and preserve uncertainty', () {
    final w = Work(Spec(rule: Rule.br50, measure: '.22 LR'));
    final t = w.spec.rule.target!;
    final b = t.recordBulls.last;
    final m = Mark(
      x: b.centerXMm,
      y: b.centerYMm,
      bull: b.id,
      choice: Choice.proposed,
      uncertaintyMm: .75,
    );
    w.marks.add(m);
    expect(boundaries(w), isEmpty);
    final xLimit = (t.innerTenDiameterMm! + w.spec.rule.gauge!) / 2;
    final scoreLimit = (t.rings.first.outerDiameterMm + w.spec.rule.gauge!) / 2;
    for (final limit in [xLimit, scoreLimit]) {
      m.x = b.centerXMm + limit;
      expect(boundaries(w), {m.id});
      m.x += 1;
      expect(boundaries(w), isEmpty);
      m.uncertaintyMm = 1.1;
      expect(boundaries(w.copy()), {m.id});
      m.uncertaintyMm = .75;
    }
    m.x = b.centerXMm + scoreLimit;
    m.choice = Choice.checked;
    expect(boundaries(w), isEmpty);
  });
  test('SCO-01 no scale, centre rule without a profile, unsupported target', () {
    final w = Work(
      Spec(rule: Rule.precision, measure: '.22 LR'),
      photo: 'test',
      marks: [Mark()],
    );
    expect(calculateScore(w), isNull);
    w.photo = null;
    expect(calculateScore(w)!.total, 10);
    w.spec.measure = '';
    expect(calculateScore(w)!.total, 10);
    w.spec.rule = Rule.custom('Club');
    expect(calculateScore(w), isNull);
  });
  test('SCO-02 snapshot and explicit misses remain stable', () async {
    visit.defaults = Spec(rule: Rule.rapid, measure: '.22 LR');
    await book.saveVisit(visit);
    final c = await book.addManual(visit, manual: false);
    c.work.marks.addAll([Mark(count: 2), Mark(miss: true)]);
    final r = await book.confirmCard(c, generation: 0);
    expect(r.outcome.toString(), '20/30');
    visit.defaults.rule = Rule.precision;
    await book.saveVisit(visit);
    await restart();
    expect(book.cards.single.active!.work.spec.rule.key, 'rapid');
    expect(book.cards.single.active!.outcome.x, 2);
  });
  test('SCO-03 BR50 requires explicit decisions, minimum per square, no penalties', () {
    final w = Work(Spec(rule: Rule.br50, measure: '.22 LR'));
    final bulls = w.spec.rule.target!.recordBulls;
    for (final b in bulls) {
      w.marks.add(Mark(x: b.centerXMm, y: b.centerYMm, bull: b.id));
    }
    expect(calculateScore(w)!.total, 250);
    expect(calculateScore(w)!.x, 25);
    final b = bulls.first;
    w.marks.add(Mark(x: b.centerXMm + 24, y: b.centerYMm + 22, bull: b.id, count: 3));
    final r = reviewed(w);
    expect(r.outcome.toString(), '244/250');
    expect(r.outcome.x, 24);
    w.marks.removeAt(1);
    expect(calculateScore(w), isNull);
    expect(() => reviewed(w), throwsFormatException);
    w.marks.add(Mark(miss: true, bull: bulls[1].id));
    expect(reviewed(w).outcome.total, 234);
  });
}

Future<void> restartEmpty(Logbook book) async {
  await book.load();
  expect(book.visits, isEmpty);
  expect(book.cards, isEmpty);
}
