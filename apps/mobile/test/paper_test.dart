import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:path/path.dart' as p;
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_logbook/detection/paper.dart';
import 'package:shooting_companion_logbook/detection/analysis.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';
import 'package:shooting_companion_logbook/media/photos.dart';

class NoScores implements Analyzer {
  int requests = 0;
  @override
  Future<Attempt> analyzePhoto(String id, Work w, File image) async {
    requests++;
    throw StateError('unexpected scoring');
  }
}

void main() {
  late Directory dir;
  late Logbook book;
  late Visit visit;
  late NoScores detector;
  late ProcessingQueue queue;
  Future<Sheet> stage(int n) async {
    final source = File(p.join(dir.path, 'source.png'));
    final image = im.Image(width: 150, height: 150);
    im.fill(image, color: im.ColorRgb8(90, 40, n));
    await source.writeAsBytes(im.encodePng(image));
    final photo = await PhotoStore(book).stage(source);
    final dated = Photo.read({
      ...photo.json(),
      'captured': '2026:09:10 12:00:${n.toString().padLeft(2, '0')}',
    });
    return book.attach(visit, dated);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('paper');
    book = Logbook(dir, background: false);
    await book.initialize();
    // Imported mixed photos only receive a print check after explicit opt-in.
    await book.setPref('experimental', true);
    visit = await book.newVisit();
    visit.defaults.measure = Spec.mixed;
    detector = NoScores();
    queue = ProcessingQueue(
      book,
      analyzer: detector,
      probe: (file) async => {
        'profile': 'precision',
        'flags': ['edges', 'color'],
      },
    );
  });
  tearDown(() async {
    await queue.idle;
    await book.close();
    await dir.delete(recursive: true);
  });
  test('Opt-out stores each photo without print checks or warnings', () async {
    await book.setPref('experimental', false);
    for (final value in ['nothing', '', Spec.mixed]) {
      visit.defaults = Spec(rule: Rule.precision, distance: '15', measure: value);
      final card = await stage(book.cards.length);
      await queue.intake(card);
      await queue.idle;
      expect(card.work.spec.measure, value);
      expect(card.attempts, isEmpty);
      expect(calculateScore(card.work), isNull);
      expect(suggestion(card), isNull);
      expect(card.work.marks, isEmpty);
      expect(photoWarnings(card), isEmpty);
    }
    expect(detector.requests, 0);
    await book.load();
    final reports = calculateReports(History(book.ordered, book.cards, Filter()).entries);
    expect(reports.attempted, 0);
    expect(reports.affected, 0);
  });
  test('Mixed scores visible on export, excluded from comparison', () async {
    visit.defaults = Spec(rule: Rule.precision, measure: Spec.mixed, distance: '15');
    final c = await book.addManual(visit);
    c.work
      ..total = '90'
      ..maximum = '100';
    await book.confirmCard(c, generation: c.generation);
    final h = History(book.ordered, book.cards, Filter());
    expect(exportCsv(h), contains(Spec.mixed));
    expect(calculateReports(h.entries).groups, isEmpty);
  });
  test('Opt-out does not inherit a profile by image or new visit', () async {
    await book.setPref('experimental', false);
    visit.defaults.measure = '';
    final c = await stage(1);
    await queue.intake(c);
    await queue.idle;
    expect(c.work.spec.rule, Rule.unknown);
    expect(c.work.spec.measure, '');
    visit.defaults = Spec(rule: Rule.rapid, distance: '20', measure: '.22 LR');
    await book.saveVisit(visit);
    final other = await stage(2);
    await queue.intake(other);
    await queue.idle;
    expect(detector.requests, 0);
    expect(other.work.spec.rule, Rule.rapid);
    expect((await book.newVisit()).defaults.measure, '');
  });
  test('Nearby photos require an explicit link and preserve both files', () async {
    final a = await stage(1), b = await stage(4), c = await stage(48);
    expect(possiblePair(b, book.cards.toList(), book.data.photos), a);
    expect(possiblePair(c, book.cards.toList(), book.data.photos), isNull);
    expect(book.cards.length, 3);
    await book.linkAsExtra(b, a);
    await book.load();
    expect(book.cards.length, 2);
    expect(book.cards.first.photos, [a.work.photo, b.work.photo]);
    expect(book.data.photos.length, 3);
    for (final f in book.data.photos.values) {
      expect(await fileDigest(book.media(f.hash)), f.hash);
    }
    final original = book.cards.first;
    await expectLater(book.linkAsExtra(original, book.cards.last), throwsFormatException);
    book.cards.last.work.note = 'not empty';
    await expectLater(book.linkAsExtra(book.cards.last, original), throwsFormatException);
  });
  test('Probe marked pending is resumed exactly once in new process', () async {
    final c = await stage(1);
    c.inspecting = true;
    await book.save(c, edited: false);
    await book.load();
    await queue.resume();
    await queue.idle;
    expect(suggestion(book.cards.single), Rule.precision);
    expect(book.cards.single.inspecting, isFalse);
  });
  test('Rotation is independent of the original and the first print check', () async {
    final f = File(p.join(dir.path, 'a.png'));
    final image = im.Image(width: 160, height: 90);
    im.fill(image, color: im.ColorRgb8(205, 181, 125));
    im.fillRect(image, x1: 0, x2: 38, y1: 0, y2: 18, color: im.ColorRgb8(0, 0, 0));
    await f.writeAsBytes(im.encodePng(image));
    final photos = PhotoStore(book);
    final original = await photos.stage(f);
    final card = await book.attach(visit, original);
    await queue.intake(card);
    await queue.idle;
    card.work.rotate(-1);
    await book.save(card);
    expect(suggestion(card), isNull);
    final left = await photos.prepare(original.hash, turns: card.work.turns);
    final saved = im.decodeJpg(await left.readAsBytes())!;
    expect((saved.width, saved.height), (90, 160));
    expect(saved.getPixel(7, 150).r, lessThan(16));
    final repeat = ProcessingQueue(
      book,
      analyzer: detector,
      probe: (file) async => {
        'profile': 'br50',
        'flags': ['blur'],
      },
    );
    await repeat.intake(card);
    await repeat.idle;
    await book.load();
    final read = book.cards.single;
    expect(read.work.turns, 3);
    expect(suggestion(read), Rule.br50);
    expect(read.printChecks.length, 2);
    expect(photoWarnings(read), ['Onscherpte']);
    final report = calculateReports(History(book.ordered, book.cards, Filter()).entries);
    expect(report.attempted, 1);
    expect(report.problems.keys, contains('Mogelijk afgesneden kaart'));
    expect(report.problems.keys, isNot(contains('Onscherpte')));
    final filter = Filter()..query = 'br50';
    expect(History(book.ordered, book.cards, filter).entries, hasLength(1));
    expect(read.work.spec.rule, Rule.unknown);
    expect(await fileDigest(book.media(original.hash)), await fileDigest(f));
    await book.delete(book.visits.single);
    expect(await left.exists(), isFalse);
  });
  test('Picker cursor and pending inspection survive interruption before callback', () async {
    final other = await stage(3);
    final input = Intake(book);
    await input.start(visit);
    await expectLater(
      input.importPhotos(
        [p.join(dir.path, 'source.png')],
        duplicate: (_) async => true,
        onImported: (_) async => throw StateError('interrupted'),
      ),
      throwsStateError,
    );
    await book.load();
    expect(input.pending!['index'], 1);
    final restored = book.cards.singleWhere((c) => c.id != other.id);
    expect(restored.inspecting, isTrue);
    await queue.resume();
    await queue.resume();
    await input.resume(duplicate: (_) async => fail('second import'), onImported: queue.intake);
    await queue.idle;
    expect(restored.printChecks, hasLength(1));
    expect(restored.inspecting, isFalse);
    expect(book.cards, hasLength(2));
    expect(input.pending, isNull);
    expect(detector.requests, 0);
  });
  test(
    'A known result can finish with just an attachment, but never hide a pending mark',
    () async {
      final card = await stage(3);
      card.work
        ..manual = true
        ..total = '8'
        ..maximum = '10'
        ..status = PhotoState.attachment;
      await book.confirmCard(card, generation: card.generation);
      await book.load();
      final read = book.cards.single;
      expect(read.open, isFalse);
      expect(read.work.status, PhotoState.attachment);
      expect(read.active!.outcome.total, 8);
      expect(read.photos.single, read.work.photo);
      read.work.marks.add(Mark(choice: Choice.pending));
      expect(() => reviewed(read.work), throwsFormatException);
    },
  );
  test('ZIP-04 archive just the filtered selection, undo, reload and reopen', () async {
    visit.defaults.measure = '';
    final a = await stage(1), b = await stage(2), outside = await stage(3);
    for (final c in [a, b]) {
      c.work.record('foto uit ZIP · test');
      await queue.intake(c);
    }
    await queue.idle;
    final filter = Filter()..open = true;
    filter.values[Facet.print] = Rule.precision.name;
    final selected = History(book.ordered, book.cards, filter);
    final versions = {
      for (final e in selected.entries)
        if (e.card.canFileTogether) e.card: e.card.generation,
    };
    expect(versions.keys, [a, b]);
    final undo = await book.setPhotoSelection(versions, filed: true);
    expect(History(book.ordered, book.cards, filter).entries, isEmpty);
    expect(outside.open, isTrue);
    expect(a.printChecks, hasLength(1));
    expect(a.work.spec.rule, Rule.unknown);
    expect(a.active, isNull);
    expect(a.label, 'Alleen foto');
    final redo = await book.setPhotoSelection(undo, filed: false);
    expect(a.open && b.open, isTrue);
    await book.setPhotoSelection(redo, filed: true);
    await book.load();
    expect(book.cards.where((c) => c.filed), hasLength(2));
    expect(book.cards.singleWhere((c) => c.open).id, outside.id);
    expect(book.data.photos, hasLength(3));
    expect(History(book.ordered, book.cards, Filter()).confirmed, isEmpty);
    final pending = {
      for (final c in book.cards)
        if (c.canReopenTogether) c: c.generation,
    };
    await book.setPhotoSelection(pending, filed: false);
    expect(book.cards.every((c) => c.open), isTrue);
    expect(detector.requests, 0);
    for (final hash in book.data.photos.keys) {
      expect(await fileDigest(book.media(hash)), hash);
    }
  });
  test('ZIP-05 a stale selection or undo cannot hide newer work', () async {
    final a = await stage(1), b = await stage(2);
    final preview = {a: a.generation, b: b.generation};
    b.work.note = 'Laten staan';
    await book.save(b);
    expect(b.canFileTogether, isFalse);
    await expectLater(book.setPhotoSelection(preview, filed: true), throwsFormatException);
    expect(a.filed || b.filed, isFalse);
    b.work.note = '';
    b.work.status = PhotoState.uncertain;
    expect(b.canFileTogether, isFalse);
    b.work.status = PhotoState.waiting;
    b.inspecting = true;
    expect(b.canFileTogether, isFalse);
    b.inspecting = false;
    await book.save(b);
    final undo = await book.setPhotoSelection({a: a.generation, b: b.generation}, filed: true);
    b.work.note = 'Later gewijzigd';
    await book.save(b);
    await expectLater(book.setPhotoSelection(undo, filed: false), throwsFormatException);
    await book.load();
    expect(book.data.cards[a.id]!.filed, isTrue);
    expect(book.data.cards[b.id]!.filed, isFalse);
    expect(book.data.cards[b.id]!.work.note, 'Later gewijzigd');
  });
  test('File a photo without a score, reopen and add a single manual result', () async {
    final card = await stage(3);
    await queue.intake(card);
    await queue.idle;
    await book.filePhoto(card, filed: true);
    await book.load();
    final read = book.cards.single;
    expect(read.open, isFalse);
    expect(read.label, 'Alleen foto');
    expect(History(book.ordered, book.cards, Filter()..open = true).entries, isEmpty);
    expect(History(book.ordered, book.cards, Filter()).confirmed, isEmpty);
    await book.filePhoto(read, filed: false);
    expect(read.open, isTrue);
    read.work
      ..manual = true
      ..total = '8'
      ..maximum = '10';
    await book.save(read);
    await book.confirmCard(read, generation: read.generation);
    await expectLater(book.filePhoto(read, filed: true), throwsFormatException);
    expect(History(book.ordered, book.cards, Filter()).confirmed.single.active!.outcome.total, 8);
  });
}
