import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/ui/common.dart';
import 'package:shooting_companion_logbook/ui/review/group.dart';

void main() {
  test('Weighted positions only, explicit misses counted separately', () {
    final work = Work(
      Spec(rule: Rule.precision),
      marks: [
        Mark(count: 3),
        Mark(x: 3, y: 4, choice: Choice.proposed),
        Mark(choice: Choice.excluded, x: -120, y: 120),
        Mark(choice: Choice.pending, x: 90, y: 120),
        Mark(miss: true, count: 2),
      ],
    );
    final stats = GroupCloud(work);
    expect(stats.count, 4);
    expect(stats.pending, 1);
    expect(stats.misses, 2);
    expect(stats.points.length, 2);
    expect(stats.inMillimetres, isTrue);
    expect(stats.centroid, const Offset(.75, 1));
    expect(stats.diameter, 5);
    expect(stats.width, 3);
    expect(stats.height, 4);
    expect(stats.meanRadius, 1.875);
    expect(stats.size(stats.diameter!), '5,0 mm');
  });

  test('BR50 combines record positions relative to each separate centre', () {
    final target = Rule.br50.target!;
    final first = target.recordBulls.first;
    final last = target.recordBulls.last;
    final practice = target.bulls.firstWhere((b) => !target.recordBulls.contains(b));
    final stats = GroupCloud(
      Work(
        Spec(rule: Rule.br50),
        marks: [
          Mark(bull: first.id, x: first.centerXMm + 2, y: first.centerYMm),
          Mark(bull: last.id, x: last.centerXMm + 2, y: last.centerYMm + 6),
          Mark(bull: practice.id, x: practice.centerXMm, y: practice.centerYMm),
          Mark(bull: practice.id, miss: true),
          Mark(bull: practice.id, choice: Choice.pending),
          Mark(bull: last.id, x: first.centerXMm, y: first.centerYMm),
          Mark(bull: last.id, x: last.centerXMm + 2, y: last.centerYMm + 6, count: 2),
        ],
      ),
    );
    expect(stats.count, 4);
    expect(stats.misses, 0);
    expect(stats.pending, 0);
    expect(stats.skipped, 1);
    expect(stats.points.length, 2);
    expect(stats.centroid!.dy, closeTo(4.5, .0001));
    expect(stats.diameter, closeTo(6, .0001));
    expect(stats.width, closeTo(0, .0001));
    expect(stats.height, closeTo(6, .0001));
  });

  test('Photo proportions preserve shape and never invent a physical scale', () {
    final work = Work(
      Spec(rule: Rule.rapid),
      photo: 'untagged',
      marks: [
        Mark(sourceX: .25, sourceY: .50),
        Mark(sourceX: .55, sourceY: .90),
        Mark(sourceX: -.75, sourceY: .25),
        Mark(),
      ],
    );
    expect(GroupCloud(work).diameter, isNull);
    work.photoAspect = 2;
    final stats = GroupCloud(work);
    expect(stats.count, 2);
    expect(stats.skipped, 2);
    expect(stats.width, closeTo(30, .0001));
    expect(stats.height, closeTo(20, .0001));
    expect(stats.size(stats.diameter!), '36,1%');
    expect(stats.inMillimetres, isFalse);
    work.photoAspect = .5;
    expect(GroupCloud(work).height, closeTo(80, .0001));
    work.spec.rule = Rule.br50;
    expect(GroupCloud(work).diameter, isNull);
  });

  test('Coincident points alone provide no spread estimate', () {
    final stats = GroupCloud(Work(Spec(rule: Rule.precision), marks: [Mark(), Mark(count: 2)]));
    expect(stats.points.length, 1);
    expect(stats.count, 3);
    expect(stats.meanRadius, isNull);
    expect(stats.diameter, isNull);
  });

  testWidgets('Collapsed by default, cloud fits a narrow screen at double text size', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 680);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final work = Work(
      Spec(rule: Rule.precision),
      marks: [Mark(y: 5), Mark(y: 10), Mark(miss: true)],
    );
    await t.pumpWidget(
      MaterialApp(
        theme: logTheme(Brightness.dark),
        home: Builder(
          builder: (c) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(2)),
            child: Scaffold(body: ListView(children: [GroupPanel(work)])),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Groepering'), findsOneWidget);
    expect(find.textContaining('1 misser'), findsOneWidget);
    expect(find.textContaining('Grootste afstand'), findsNothing);
    await t.tap(find.text('Groepering'));
    await t.pumpAndSettle();
    expect(find.textContaining('Grootste afstand · 5,0 mm'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
