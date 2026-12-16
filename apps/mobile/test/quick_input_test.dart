import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';

void main() {
  late Directory root;
  late Logbook book;
  late Visit v;
  Future<void> start() async {
    book = Logbook(root, background: false);
    await book.initialize();
  }

  Future<void> restart() async {
    await book.close();
    await start();
    v = book.visits.single;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('book-quick');
    await start();
    v = await book.newVisit();
  });
  tearDown(() async {
    await book.close();
    await root.delete(recursive: true);
  });
  test('Zonder schaal blijven alleen posities bewaard en zijn ze weer te bewerken', () async {
    expect(book.photoAnalysisEnabled, isFalse);
    final c = await book.attach(v, Photo('1' * 64, 18, 800, 400, 1, now()));
    c.work.marks.add(Mark(sourceX: .13, sourceY: .29));
    c.work.photoAspect = 2;
    c.work.refresh();
    await book.savePositions(c);
    await restart();
    final stored = book.cards.single;
    expect(stored.open, isFalse);
    expect(stored.canReopenTogether, isFalse);
    expect(stored.label, 'Punten bewaard');
    expect(stored.work.photoAspect, 2);
    expect(stored.active, isNull);
    expect(stored.work.marks.single.sourceY, .29);
    expect(calculateScore(stored.work), isNull);
    expect(History(book.visits, book.cards, Filter()).confirmed, isEmpty);
    await book.filePhoto(stored, filed: false);
    expect(stored.open, isTrue);
    stored.work.marks.single.choice = Choice.pending;
    await expectLater(book.savePositions(stored), throwsFormatException);
    expect(stored.filed, isFalse);
  });
  test('Deelwaarden, pauze en correctie leveren één CSV-regel en één actieve score', () async {
    final start = DateTime(2026, 1, 3, 23, 55);
    DateTime at(int minute) => start.add(Duration(minutes: minute));
    v.setTimes(start, at(5));
    v.setClosedAt(false, at(15));
    v.setClosedAt(true, at(22));
    await book.saveVisit(v);
    final c = await book.addManual(v);
    c.work.perPoint = true;
    c.work.entries.addAll(['X', '9', '0']);
    await book.save(c);
    await book.confirmCard(c, generation: c.generation);
    c.work.entries[1] = '8';
    await book.save(c);
    await restart();
    final s = book.cards.single;
    expect(s.active!.outcome.total, 19);
    expect(s.work.pointResult!.total, 18);
    await book.confirmCard(s, generation: s.generation);
    expect(s.revisions, hasLength(2));
    expect(s.active!.outcome.x, 1);
    expect(s.active!.outcome.count, 3);
    final csv = exportCsv(History(book.visits, book.cards, Filter()));
    expect(csv.trim().split('\r\n'), hasLength(2));
    expect(csv, contains('X 8 0'));
    expect(csv, contains('2026-01-04T00:17:00'));
    expect(csv, contains('720;600;'));
    expect(s.active!.outcome.maximum, 30);
  });
  test('De standaardkaart is direct bruikbaar zonder kaliber of bezoekgegevens', () async {
    final c = await book.addManual(v, manual: false);
    expect(c.work.spec.rule.key, Rule.precision.key);
    expect(c.work.spec.centreOnly, isTrue);
    expect(c.work.spec.meters, isNull);
    c.work.marks.add(Mark());
    await book.save(c);
    await book.confirmCard(c, generation: c.generation);
    expect(c.active!.outcome.total, 10);
    final oldGeneration = c.generation;
    c.work.note = 'Nieuwere invoer';
    await book.save(c);
    await expectLater(
      book.attach(
        v,
        Photo('a' * 64, 1, 32, 32, 1, now()),
        sheet: c,
        expectedGeneration: oldGeneration,
      ),
      throwsA(isA<PhotoChanged>()),
    );
    await restart();
    expect(book.cards.single.work.note, 'Nieuwere invoer');
    expect(book.cards.single.photos, isEmpty);
  });
}
