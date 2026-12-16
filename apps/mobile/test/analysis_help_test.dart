import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';
import 'package:shooting_companion_logbook/ui/analysis.dart';
import 'package:shooting_companion_logbook/ui/common.dart';
import 'package:shooting_companion_logbook/ui/review.dart';

Spec standard() => Spec(rule: Rule.precision, distance: '15');
Sheet total(Visit visit, String points, {Spec? spec, String maximum = '100', String count = ''}) {
  final work = Work(
    spec ?? standard(),
    manual: true,
    total: points,
    maximum: maximum,
    count: count,
  );
  return Sheet(visit.id, work, dirty: false, revisions: [reviewed(work)]);
}

void main() {
  test('Manual default keeps comparable totals and point lists together, without mixing rules', () {
    final v = Visit();
    final list = Work(standard(), manual: true, perPoint: true)..entries.addAll(['X', '9']);
    final diagram = Work(standard())..marks.add(Mark());
    final first = total(v, '87');
    final h = History(
      [v],
      [
        first,
        Sheet(v.id, list, revisions: [reviewed(list)]),
        Sheet(v.id, diagram, revisions: [reviewed(diagram)]),
        total(v, '77', spec: standard()..measure = 'Anders'),
        total(v, '66', count: '8'),
        total(v, '85', spec: standard()..measure = Spec.mixed),
        total(v, '83', spec: standard()..distance = ''),
        total(v, '79', maximum: ''),
      ],
      Filter(),
    );
    final report = calculateReports(h.entries);
    final trend = report.groups[first.active!.cohort]!;
    expect(trend.entries, hasLength(2));
    expect(trend.total, 106);
    expect(trend.maximum, 120);
    expect(report.groups, hasLength(4));
    expect(report.missing, 3);
    expect(report.mixed, 1);
    expect(h.entries[5].comparisonNote, contains('Gemengd'));
    expect(h.entries[6].comparisonNote, contains('afstand'));
    expect(h.entries[7].comparisonNote, contains('maximum'));
    expect(h.entries[7].active!.outcome.percent, isNull);
  });
  test('Results show newest cards within a visit, retain positions and omit open drafts', () {
    final a = Visit(), b = Visit(date: DateTime(2020));
    final marks = Sheet(a.id, Work(Spec(), marks: [Mark(sourceX: .2, sourceY: .4)]), filed: true);
    final h = History(
      [a, b],
      [total(a, '77'), marks, Sheet(a.id, Work(Spec())), total(b, '66')],
      Filter(),
    );
    expect(h.results.map((e) => e.active?.outcome.total), [null, 77, 66]);
    expect(h.results.first.comparisonNote, 'Posities zonder score');
  });
  testWidgets('A standalone total has no implied percentage and opens its own editor', (t) async {
    final book = Logbook(Directory.systemTemp, background: false);
    final v = Visit();
    final c = total(v, '87', spec: Spec(), maximum: '');
    book.data.visits[v.id] = v;
    book.data.cards[c.id] = c;
    await t.pumpWidget(
      MaterialApp(
        theme: logTheme(Brightness.light),
        locale: const Locale('nl'),
        supportedLocales: const [Locale('nl')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: AnalysisScreen(book, filter: Filter())),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('87 punten'), findsOneWidget);
    expect(find.textContaining('Geen percentage zonder maximum'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await t.tap(find.text('87 punten'));
    await t.pumpAndSettle();
    expect(t.widget<ReviewScreen>(find.byType(ReviewScreen)).card, same(c));
  });
}
