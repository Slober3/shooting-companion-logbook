import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';

void main() {
  late Directory dir;
  late Logbook book;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('multi-card');
    book = Logbook(dir, background: false);
    await book.initialize();
  });
  tearDown(() async {
    await book.close();
    await dir.delete(recursive: true);
  });
  test('Batch fills blanks once without overwriting choices or reviewed photos', () async {
    final v = await book.newVisit();
    for (var i = 1; i <= 5; i++) {
      await book.attach(v, Photo(i.toString().padLeft(64, '0'), 1200, 256, 256, 1, now()));
    }
    final list = book.forVisit(v.id);
    list.first.work.spec.distance = '25';
    await book.save(list.first);
    list[1].work.spec.rule = Rule.rapid;
    await book.save(list[1]);
    list[2].work
      ..manual = true
      ..total = '8'
      ..maximum = '10';
    await book.confirmCard(list[2], generation: list[2].generation);
    list[3].work.status = PhotoState.uncertain;
    await book.save(list[3]);
    v.defaults = Spec(
      rule: Rule.precision,
      measure: '.22 LR',
      distance: '15',
      expected: '10',
      discipline: 'Test',
    );
    await book.saveVisit(v);
    final updated = await book.completeDefaults(v);
    expect(updated, [list[0], list[4]]);
    expect(await book.completeDefaults(v), isEmpty);
    await book.load();
    final result = book.cards.toList();
    expect(result[0].work.spec.meters, 25);
    expect(result[0].work.spec.rule, Rule.precision);
    expect(result[1].work.spec.rule, Rule.rapid);
    expect(result[2].active!.outcome.total, 8);
    expect(result[3].work.status, PhotoState.uncertain);
    expect(result[3].work.spec.measure, '');
    expect(result.last.work.spec.count, isNull);
    expect(result.last.work.spec.meters, 15);
  });
  test('Repeat setup keeps new score blank, preserves original and can opt out', () async {
    final v = await book.newVisit();
    v.place = 'Recent';
    v.defaults = Spec(rule: Rule.precision, measure: '.22 LR', distance: '15');
    await book.saveVisit(v);
    final c = await book.addManual(v);
    c.work
      ..total = '23'
      ..maximum = '30'
      ..count = '3'
      ..x = '1'
      ..note = 'Only this card';
    final r = await book.confirmCard(c, generation: 0);
    final copy = await book.addManual(v, repeat: r);
    expect(
      [copy.work.total, copy.work.x, copy.work.note, copy.work.maximum, copy.work.count],
      ['', '', '', '30', ''],
    );
    expect(copy.active, isNull);
    expect(copy.work.spec.title, r.work.spec.title);
    final next = await book.newVisit();
    expect(next.place, v.place);
    await book.setPref('recent', false);
    expect((await book.newVisit()).place, '');
  });
  test('Visit totals are compared only within one group', () async {
    for (int i = 0; i < 3; i++) {
      final v = await book.newVisit();
      v.date = DateTime(2026, 1, i + 1);
      v.defaults = Spec(
        rule: i == 2 ? Rule.rapid : Rule.precision,
        measure: '.22 LR',
        distance: '15',
      );
      final c = await book.addManual(v);
      c.work
        ..total = '${80 + i * 3}'
        ..maximum = '100';
      await book.confirmCard(c, generation: 0);
    }
    final reports = calculateReports(History(book.ordered, book.cards, Filter()).entries);
    final first = reports.groups.values.singleWhere((g) => g.visits == 2);
    expect(first.byVisit.last.differenceFrom(first.byVisit.first), 3);
    expect(first.differenceFrom(reports.groups.values.singleWhere((g) => g.visits == 1)), isNull);
  });
}
