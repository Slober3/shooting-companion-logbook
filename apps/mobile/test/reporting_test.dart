import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';

Spec spec() => Spec(rule: Rule.precision, distance: '15', measure: '.22 LR', discipline: 'Test');
Sheet result(Visit v, int a, int b, {Spec? group}) {
  final w = Work(group ?? spec(), manual: true, total: '$a', maximum: '$b', count: '${b ~/ 10}');
  return Sheet(
    v.id,
    w,
    dirty: false,
    revisions: [Revision(newId(), now(), w.copy(), Outcome(a, b, b ~/ 10, null))],
  );
}

void main() {
  test('ANA-01 totals weighted by maximum, multiple cards per day', () {
    final v = Visit(), v2 = Visit(date: DateTime(2026, 1, 1));
    final entries = [result(v, 42, 50), result(v, 181, 200), result(v2, 88, 100)];
    final t = calculateReports(History([v, v2], entries, Filter()).entries).groups.values.single;
    expect(t.total, 311);
    expect(t.maximum, 350);
    expect(t.percent, closeTo(88.857, 0.001));
    expect(t.visits, 2);
    expect(t.entries.first.visit.date, v2.date);
  });
  test('ANA-02 comparable rules, distances, discipline, scale, unit and unknowns', () {
    final v = Visit();
    final list = [
      result(v, 9, 10),
      result(v, 8, 10, group: spec()..distance = '15,0'),
      result(v, 7, 10, group: spec()..distance = '25'),
      result(v, 6, 10, group: spec()..measure = 'Anders'),
      result(v, 9, 10, group: spec()..discipline = 'Sport'),
      result(v, 10, 10, group: spec()..rule = Rule.rapid),
      result(
        v,
        4,
        10,
        group: spec()..rule = Rule.read({...Rule.precision.json(), 'edition': '2024'}),
      ),
      result(v, 8, 10, group: spec()..distance = ''),
      result(v, 5, 10, group: Spec()),
      result(v, 8, 10, group: spec()..measure = ''),
    ];
    final report = calculateReports(History([v], list, Filter()).entries);
    expect(report.missing, 2);
    expect(report.groups.length, 7);
    final standard = report.groups[list.last.active!.cohort]!;
    expect(standard.entries.single.card, same(list.last));
    expect(standard.title, contains('Handmatig · standaard'));
    expect(report.groups.values.first.entries.length, 2);
  });
  test('ANA-03 first attempt per card, proposal is immutable and manual excluded', () {
    final v = Visit();
    final c = result(v, 10, 10);
    final w = c.work
      ..manual = false
      ..photo = 'A'
      ..trial = 'first'
      ..status = PhotoState.checked;
    Attempt trial(String id, {bool ok = false}) => Attempt(
      id: id,
      at: now(),
      photo: 'A',
      spec: spec(),
      elapsed: 10,
      engine: 'fixture',
      issues: ok ? ['Reflectie'] : ['Schaal', 'Schaal'],
      marks: [],
      failure: ok ? null : 'Fout',
      proposal: ok ? const Outcome(9, 10, 1, 0) : null,
    );
    c.attempts.addAll([trial('failed'), trial('first', ok: true), trial('again', ok: true)]);
    final h = History([v], [c], Filter());
    expect(calculateReports(h.entries).pairs, isEmpty);
    w.record('verplaatst');
    w.record('toegevoegd');
    w.record('verwijderd');
    c.revisions.add(Revision(newId(), now(), w.copy(), const Outcome(8, 10, 1, 0)));
    c.revisions.add(Revision(newId(), now(), w.copy(), const Outcome(7, 10, 1, 0)));
    final report = calculateReports(h.entries);
    expect(report.pairs.single.delta, -1);
    expect(report.average, 10);
    expect(report.groups.values.single.total, 7);
    expect([report.added, report.removed, report.moved], [1, 1, 1]);
    expect(report.attempted, 1);
    expect(report.affected, 1);
    expect(report.problems.keys, ['Schaal']);
    expect(report.problems['Schaal']!.length, 1);
  });
  test('ANA-04 different maximum counts corrections but excludes incomparable totals', () {
    final v = Visit();
    final c = result(v, 10, 10);
    final w = c.work
      ..manual = false
      ..photo = 'A'
      ..trial = 'first'
      ..status = PhotoState.checked;
    c.attempts.add(
      Attempt(
        id: 'first',
        at: now(),
        photo: 'A',
        spec: spec(),
        elapsed: 1,
        engine: 'test',
        issues: [],
        marks: [],
        proposal: const Outcome(9, 10, 1, 0),
      ),
    );
    w.record('toegevoegd');
    c.revisions.add(Revision(newId(), now(), w.copy(), const Outcome(15, 20, 2, 0)));
    w.record('verwijderd');
    c.revisions.add(Revision(newId(), now(), w.copy(), const Outcome(9, 10, 1, 0)));
    final report = calculateReports(History([v], [c], Filter()).entries);
    expect(report.pairs, isEmpty);
    expect(report.differentMaximum.single.review.outcome.maximum, 20);
    expect(report.average, isNull);
    expect([report.added, report.removed], [1, 0]);
  });
  test('LOG-03 EXP-01 visit date, active result and CSV selection stay consistent', () {
    final v = Visit(date: DateTime(2020, 5, 6), place: 'Gent', notes: '=SUM(A1)\n"Zürich";');
    final c = result(v, 9, 10);
    c.work.spec.distance = '99';
    c.dirty = true;
    final b = result(v, 10, 10, group: spec()..distance = '20');
    final f = Filter()
      ..query = 'gent Test'
      ..from = DateTime(2026, 12, 1)
      ..until = DateTime(2026, 12, 15);
    f.values[Facet.distance] = '15 m';
    f.values[Facet.method] = 'Handmatig';
    f.values[Facet.place] = 'Gent';
    final list = [c, b, Sheet(v.id, Work(spec()))];
    expect(History([v], list, f).entries, isEmpty);
    v.date = DateTime(2026, 12, 15);
    final h = History([v], list, f);
    expect(h.entries.single.card, c);
    final bytes = csvBytes(h), csv = utf8.decode(bytes);
    expect(bytes.take(3), [239, 187, 191]);
    expect(csv, contains('2026-12-15'));
    expect(csv, contains(";9;10;90,0;"));
    expect(csv, contains('''"'=SUM(A1)\n""Zürich"";"'''));
    expect(csv, contains(c.id));
    expect(csv, isNot(contains(b.id)));
    expect(csv.split('\r\n').length, 3);
    f.clear();
    f.open = true;
    expect(History([v], list, f).entries.length, 2);
    expect(History([v], list, f).confirmed.length, 1);
  });
  test('CSV escapes formula prefixes and quotes', () {
    for (final value in [
      ' =1+1',
      '+sum',
      '-12',
      '@text',
      '\rnew',
      '\ntest',
      '\tvalue',
      '\uFEFF@x',
    ]) {
      expect(csvCell(value), startsWith('"\''), reason: value);
    }
    expect(csvCell('A;"B"'), '"A;""B"""');
    expect(csvCell(null), '');
  });
  test('5,000 cards remain addressable and return one matching group', () {
    final visits = List.generate(1000, (i) => Visit(place: 'Stand ${i % 4}'));
    final cards = [
      for (final v in visits)
        for (int j = 0; j < 5; j++) result(v, 10, 10),
    ];
    final timer = Stopwatch()..start();
    final h = History(visits, cards, Filter());
    expect(h.visits.length, 1000);
    expect(h.confirmed.length, 5000);
    final ms = timer.elapsedMilliseconds;
    final report = calculateReports(h.entries);
    expect(report.groups.values.single.maximum, 50000);
    // ignore: avoid_print
    print(
      'Host, 5000 kaarten, gegevensselectie $ms ms, inclusief analyse ${timer.elapsedMilliseconds} ms. Zonder schermopbouw.',
    );
  });
}
