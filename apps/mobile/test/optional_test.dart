import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';

void main() {
  Work input({Rule? rule, String score = '83', String maximum = '', String count = ''}) => Work(
    Spec(rule: rule ?? Rule.precision, distance: '25', measure: 'Lokaal', expected: '10'),
    manual: true,
    total: score,
    maximum: maximum,
    count: count,
  );

  test('Manual totals stand alone. Expected counts never supply a denominator', () {
    for (final total in ['0', '83', '1000']) {
      final work = input(score: total);
      expect(work.spec.cohort, isNotNull);
      expect(work.inferredMaximum, isNull);
      final saved = Revision.read(cloneJson(reviewed(work).json()));
      expect(saved.outcome.total, int.parse(total));
      expect(saved.outcome.toString(), total);
      expect(saved.outcome.percent, isNull);
      expect(saved.outcome.maximum, isNull);
      expect(saved.cohort, isNull);
      expect(saved.work.maximum, isEmpty);
      expect(saved.work.count, isEmpty);
    }
  });

  test('An actual count supplies ten per entry. An explicit maximum takes precedence', () {
    for (final rule in [Rule.unknown, Rule.rapid, Rule.precision]) {
      final work = input(rule: rule, count: ' 10 ');
      final saved = Revision.read(cloneJson(reviewed(work).json()));
      expect(saved.outcome.toString(), '83/100');
      expect(saved.outcome.percent, 83);
      expect(saved.work.maximum, isEmpty);
      work.maximum = '125';
      expect(manualResult(work).maximum, 125);
      work.maximum = '';
      work.count = '8';
      expect(() => manualResult(work), throwsFormatException);
    }
  });

  test('A custom card has no implicit points per entry. BR50 stays fixed at 250', () {
    final custom = input(rule: Rule.custom('Test'), count: '5')..x = '2';
    final saved = Revision.read(cloneJson(reviewed(custom).json()));
    expect(saved.outcome.count, 5);
    expect(saved.outcome.x, 2);
    expect(saved.outcome.maximum, isNull);
    expect(saved.cohort, isNull);
    custom.maximum = '90';
    expect(manualResult(custom).maximum, 90);
    final br = input(rule: Rule.br50, maximum: '99', count: '8');
    expect(br.inferredMaximum, 250);
    expect(manualResult(br).maximum, 250);
    br.total = '251';
    expect(() => reviewed(br), throwsFormatException);
  });

  test('Point lists and positioned entries always carry a calculated maximum', () {
    final points = input()
      ..perPoint = true
      ..entries.addAll(['X', '7', '0']);
    final diagram = input()
      ..manual = false
      ..marks.add(Mark());
    expect(reviewed(points).outcome.maximum, 30);
    expect(reviewed(diagram).outcome.maximum, 10);
    for (final work in [points, diagram, input(rule: Rule.br50), input(count: '10')]) {
      final raw = cloneJson(reviewed(work).json());
      raw['outcome']['max'] = null;
      expect(() => Revision.read(raw), throwsFormatException);
    }
  });

  test('Existing numeric maxima are restored exactly, without recalculation', () {
    final old = reviewed(input(count: '10', maximum: '120')).json();
    final saved = Revision.read(cloneJson(old));
    expect(saved.json(), old);
    expect(saved.outcome.toString(), '83/120');
    expect(saved.cohort, isNotNull);
    expect(saved.outcome.percent, closeTo(69.167, .001));
  });

  test('An unknown maximum never masks invalid input or damaged JSON', () {
    for (final work in [
      input(score: ''),
      input(score: '-1'),
      input(score: '10000001'),
      input(count: '0'),
      input(count: 'letters'),
      input(maximum: '0'),
      input(maximum: '0xFF'),
      input(maximum: '82'),
      input(count: '10')..x = '11',
    ]) {
      expect(() => reviewed(work), throwsFormatException);
    }
    final valid = reviewed(input()).json();
    for (final change in <void Function(Json)>[
      (j) => j.remove('max'),
      (j) => j['max'] = '100',
      (j) => j['score'] = -1,
      (j) => j['score'] = 85,
      (j) => j['n'] = 3,
      (j) => j['x'] = 1.1,
    ]) {
      final raw = cloneJson(valid);
      change(object(raw['outcome']));
      expect(() => Revision.read(raw), throwsFormatException);
    }
    expect(() => Outcome.read(object(valid['outcome'])), throwsFormatException);
  });
}
