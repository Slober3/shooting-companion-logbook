import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/ui/common.dart';
import 'package:shooting_companion_logbook/ui/app.dart';
import 'package:shooting_companion_logbook/ui/analysis.dart';
import 'package:shooting_companion_logbook/ui/board.dart';
import 'package:shooting_companion_logbook/ui/history.dart';
import 'package:shooting_companion_logbook/ui/review.dart';
import 'package:shooting_companion_logbook/ui/visit.dart';
import 'package:shooting_companion_logbook/ui/settings.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';

// Widget tests use a simulated clock. Capture the save contract synchronously
// here and verify actual SQLite transactions in logbook_test and on Android.
class ReviewBook extends Logbook {
  ReviewBook(super.root) : super(background: false);
  late Json saved;
  @override
  Future<void> save(Sheet sheet, {bool edited = true}) async {
    if (edited) sheet.touch();
    saved = cloneJson(sheet.json());
    publish();
  }
}

void main() {
  test('BR50 labels match the printed cells despite sighters, repeats and missing data', () {
    final marks = [
      Mark(bull: 'sighter-left-1', reason: 'Proefroos', choice: Choice.excluded),
      Mark(bull: 'record-1'),
      Mark(bull: 'record-1'),
      Mark(bull: 'record-25'),
      Mark(bull: 'record-6', miss: true),
      Mark(reason: 'Vakgrens'),
    ];
    expect(
      [for (final (i, m) in marks.indexed) m.badge(Rule.br50, i)],
      ['Proef L1', '1', '1', '25', '6', '?'],
    );
    expect(marks[3].caption(Rule.br50, 3), 'Vak 25');
    expect(marks[4].caption(Rule.br50, 4), 'Vak 6 · Misser');
    expect(marks.last.caption(Rule.br50, 5), 'Vak onbekend');
    expect(Mark().caption(Rule.precision, 3), 'Markering 4');
  });

  late Directory folder;
  late Logbook book;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('layout');
    book = ReviewBook(folder);
    await book.initialize();
  });
  tearDown(() async {
    await book.close();
    await folder.delete(recursive: true);
  });
  Future<void> size(WidgetTester t, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Future<void> show(WidgetTester t, Widget child, {double zoom = 1, double keyboard = 0}) async {
    await t.pumpWidget(
      MaterialApp(
        theme: logTheme(zoom > 1 ? Brightness.dark : Brightness.light),
        locale: const Locale('nl'),
        supportedLocales: const [Locale('nl')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (c) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: TextScaler.linear(zoom),
              viewInsets: EdgeInsets.only(bottom: keyboard),
            ),
            child: child,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: '${child.runtimeType} scale=$zoom');
  }

  void populate() {
    for (var i = 1; i <= 3; i++) {
      final v = Visit(date: DateTime(2026, 12, i * 4), place: 'Sportcentrum', notes: 'Notitie');
      book.data.visits[v.id] = v;
      v.defaults = Spec(rule: Rule.precision, measure: '.22 LR', distance: '15');
      final w = Work(v.defaults.copy(), manual: true, total: '88', maximum: '100', count: '10');
      final sheet = Sheet(
        v.id,
        w,
        revisions: [Revision(newId(), now(), w.copy(), Outcome(85 + i, 100, 10, 1))],
        dirty: false,
      );
      book.data.cards[sheet.id] = sheet;
    }
  }

  testWidgets('empty shell and all three destinations work in Dutch', (t) async {
    await size(t, const Size(360, 720));
    await t.pumpWidget(LogApp(book));
    await t.pumpAndSettle();
    expect(find.text('Mijn eerste beurt'), findsOneWidget);
    await t.tap(find.text('Historiek'));
    await t.pumpAndSettle();
    expect(find.text('Nog geen beurten geregistreerd.'), findsOneWidget);
    await t.tap(find.text('Analyse'));
    await t.pumpAndSettle();
    expect(find.textContaining('Voeg een kaart toe'), findsOneWidget);
    await t.tap(find.byTooltip('Instellingen'));
    await t.pumpAndSettle();
    expect(find.text('Experimentele fotovoorstellen'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Review queue shows progress and uses the correct final action', (t) async {
    await size(t, const Size(360, 720));
    populate();
    final card = book.cards.first..touch();
    await show(t, ReviewScreen(book, card, step: 2, steps: 5));
    expect(find.text('Controle 2 van 5'), findsOneWidget);
    expect(find.text('Bevestigen & volgende'), findsOneWidget);
    await show(t, ReviewScreen(book, card, step: 5, steps: 5, key: UniqueKey()), zoom: 2);
    expect(find.text('Bevestigen'), findsOneWidget);
    expect(find.text('Bevestigen & volgende'), findsNothing);
  });
  testWidgets('An archive preview skips a pending review and can be cancelled', (t) async {
    await size(t, const Size(360, 740));
    final v = Visit();
    book.data.visits[v.id] = v;
    for (final state in [PhotoState.waiting, PhotoState.uncertain, PhotoState.waiting]) {
      final c = Sheet(
        v.id,
        Work(
          Spec(measure: Spec.mixed),
          photo: '0' * 64,
          status: state,
        ),
      );
      book.data.cards[c.id] = c;
    }
    final filter = Filter()..open = true;
    await show(t, Scaffold(body: HistoryScreen(book, filter: filter)), zoom: 2);
    final selection = find.text('Alleen als foto bewaren · 2 kaarten');
    await t.ensureVisible(selection);
    await t.pumpAndSettle();
    await t.tap(selection);
    await t.pumpAndSettle();
    expect(find.text('Als foto bewaren'), findsOneWidget);
    await t.tap(find.text('Annuleren'));
    await t.pumpAndSettle();
    expect(book.cards.every((c) => c.open), isTrue);
    expect(t.takeException(), isNull);
  }, timeout: const Timeout(Duration(seconds: 45)));
  testWidgets('REV-01 edit at zoom, move, remove, undo and keep both screen and store in sync', (
    t,
  ) async {
    await size(t, const Size(412, 920));
    final visit = Visit();
    book.data.visits[visit.id] = visit;
    final card = Sheet(visit.id, Work(Spec(rule: Rule.precision, measure: '.22 LR')));
    book.data.cards[card.id] = card;
    await show(t, ReviewScreen(book, card));
    final viewer = find.descendant(
      of: find.byType(Board),
      matching: find.byType(InteractiveViewer),
    );
    Future<void> tap(Finder item) async {
      await t.tap(item);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }

    await tap(find.text('Punt'));
    await tap(viewer);
    final id = card.work.marks.single.id;
    expect(card.work.marks.single.x, closeTo(0, .1));
    await tap(find.byTooltip('Inzoomen'));
    expect(card.work.marks.single.x, closeTo(0, .1));
    await tap(viewer);
    await tap(find.text('Verplaatsen'));
    await t.tapAt(t.getCenter(viewer) + const Offset(36, 0));
    await t.pumpAndSettle();
    final changed = card.work.marks.single.x;
    expect(changed, greaterThan(0));
    expect(card.work.marks.single.id, id);
    await tap(find.byTooltip('Volledige kaart'));
    await tap(viewer);
    await tap(find.text('Verwijderen'));
    expect(card.work.marks, isEmpty);
    await tap(find.byTooltip('Ongedaan maken'));
    expect(card.work.marks.single.x, changed);
    final restored = Sheet.read((book as ReviewBook).saved);
    expect(restored.work.marks.single.x, changed);
    expect(restored.work.marks.single.id, id);
  }, timeout: const Timeout(Duration(seconds: 50)));
  for (final factor in [1.0, 2.0]) {
    testWidgets('phone, text $factor, logbook and history', (t) async {
      await size(t, const Size(340, 700));
      populate();
      await show(t, Shell(book), zoom: factor);
      await show(
        t,
        Scaffold(body: HistoryScreen(book, filter: Filter())),
        zoom: factor,
      );
      await show(t, Settings(book), zoom: factor);
      await show(t, Profiles(book), zoom: factor);
    });
    testWidgets('phone, text $factor, analysis and comparison', (t) async {
      await size(t, const Size(340, 700));
      populate();
      await show(
        t,
        Scaffold(body: AnalysisScreen(book, filter: Filter())),
        zoom: factor,
      );
      final comparison = find.text('Beurten vergelijken');
      if (comparison.evaluate().isNotEmpty) {
        await t.ensureVisible(comparison);
        await t.pumpAndSettle();
        await t.tap(comparison, warnIfMissed: false);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    });
    testWidgets('phone, text $factor, data entry with keyboard', (t) async {
      await size(t, const Size(340, 700));
      populate();
      await show(t, VisitScreen(book, book.visits.last, fresh: true), zoom: factor);
      await show(t, ReviewScreen(book, book.cards.last), zoom: factor, keyboard: 285);
      expect(find.text('Score'), findsOneWidget);
      await show(t, ReviewScreen(book, book.cards.last), zoom: factor);
    });
    testWidgets('phone, text $factor, placed marks and grid', (t) async {
      await size(t, const Size(340, 700));
      populate();
      final c = book.cards.last;
      c.work = Work(
        Spec(rule: Rule.precision, measure: '.22 LR'),
        marks: [Mark(x: 2, y: 4)],
      );
      c.touch();
      await show(t, ReviewScreen(book, c), zoom: factor);
      c.work = Work(Spec(rule: Rule.br50, measure: '.22 LR'));
      await show(t, ReviewScreen(book, c, key: UniqueKey()), zoom: factor);
      expect(find.textContaining('25 vakken ingevuld'), findsOneWidget);
    });
  }
}
