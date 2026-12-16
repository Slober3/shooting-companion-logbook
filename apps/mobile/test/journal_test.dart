import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart' show reviewed;
import 'package:shooting_companion_logbook/ui/common.dart';
import 'package:shooting_companion_logbook/ui/home.dart';
import 'package:shooting_companion_logbook/ui/journal/quick_add.dart';
import 'package:shooting_companion_logbook/ui/journal/visit_time.dart';
import 'package:shooting_companion_logbook/ui/review.dart';
import 'package:shooting_companion_logbook/ui/visit.dart';

/// Navigation tests run under Flutter's simulated clock. Check cancellation
/// against real SQLite separately, without a test widget's simulated clock.
class _WidgetBook extends Logbook {
  _WidgetBook(super.root) : super(background: false);
  bool rebuildBeforeReturning = false;
  // Every mutation in this test double completes synchronously. Awaiting a
  // real database tail from setUp would leave the fake widget clock blocked.
  @override
  Future<void> flush() async {}

  @override
  Future<void> saveVisit(Visit visit) async {
    data.visits[visit.id] = visit;
    publish();
    if (rebuildBeforeReturning) await WidgetsBinding.instance.endOfFrame;
  }

  @override
  Future<void> save(Sheet sheet, {bool edited = true}) async {
    if (edited) sheet.touch();
    publish();
  }

  @override
  Future<Revision> confirmCard(Sheet c, {required int generation}) async {
    expect(c.generation, generation);
    final revision = reviewed(c.work);
    c.revisions.add(revision);
    c.work = revision.work.copy();
    c.dirty = false;
    c.generation++;
    publish();
    return revision;
  }

  @override
  Future<Sheet> addManual(
    Visit v, {
    bool manual = true,
    bool perPoint = false,
    Revision? repeat,
  }) async {
    final s = v.defaults.copy();
    if (!manual) s.rule = Rule.precision;
    final card = Sheet(v.id, Work(s, manual: manual, perPoint: perPoint));
    data.cards[card.id] = card;
    publish();
    return card;
  }

  @override
  Future<void> delete(Visit visit, {Sheet? only}) async {
    if (only == null) {
      data.cards.removeWhere((_, c) => c.visit == visit.id);
      data.visits.remove(visit.id);
    } else {
      data.cards.remove(only.id);
    }
    publish();
  }
}

void main() {
  test('Only a cancelled, empty quick visit is removed in SQLite', () async {
    final dir = await Directory.systemTemp.createTemp('quick-visit');
    final book = Logbook(dir, background: false);
    try {
      await book.initialize();
      await withVisit(book, null, (visit) async {});
      await book.load();
      expect(book.visits, isEmpty);
      final previous = await book.newVisit();
      await withVisit(book, previous, (visit) async {});
      await withVisit(book, null, (visit) async {
        visit.notes = 'Bewaren';
        await book.saveVisit(visit);
      });
      await withVisit(book, null, (visit) => Intake(book).start(visit, camera: true));
      await book.load();
      expect(book.visits, hasLength(3));
      expect(book.data.visits, contains(previous.id));
      expect(book.visits.elementAt(1).notes, 'Bewaren');
      expect(Intake(book).pending?['visit'], book.visits.last.id);
    } finally {
      await book.close();
      await dir.delete(recursive: true);
    }
  });

  late _WidgetBook book;
  Future<void> journal(WidgetTester t, {double scale = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(354, 752);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: logTheme(Brightness.light),
        locale: const Locale('nl'),
        supportedLocales: const [Locale('nl')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: book,
            builder: (context, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: Journal(book, () {}, () {}),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  group('Logboek', () {
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('journal-ui');
      book = _WidgetBook(dir);
      await book.initialize();
    });
    tearDown(() async {
      await book.close();
      await book.root.delete(recursive: true);
    });
    testWidgets('One tap starts a score or diagram today, never in an older visit', (t) async {
      final yesterday = Visit(date: DateTime.now().subtract(const Duration(days: 2)));
      await book.saveVisit(yesterday);
      await journal(t);
      for (final name in ['Aanduiden', 'Score', 'Camera', 'Foto’s']) {
        expect(find.text(name).hitTestable(), findsOneWidget);
      }
      for (final name in ['Aanduiden', 'Score']) {
        await t.tap(find.text(name));
        await t.pumpAndSettle();
        expect(find.byType(ReviewScreen), findsOneWidget);
        expect(find.byType(VisitScreen, skipOffstage: false), findsNothing);
        expect(book.visits, hasLength(2));
        expect(book.cards.single.visit, isNot(yesterday.id));
        expect(book.cards.single.work.manual, name == 'Score');
        expect(book.cards.single.work.perPoint, name == 'Score');
        expect(book.cards.single.work.maximum, isEmpty);
        expect(find.text('Verwacht aantal'), findsNothing);
        expect(find.text('Maximum'), findsNothing);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(book.cards, isEmpty);
        expect(book.visits.single, same(yesterday));
      }
    });
    testWidgets(
      'Next survives a replaced launcher, keeps mode and removes only a blank last card',
      (t) async {
        book.rebuildBeforeReturning = true;
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: book,
                builder: (_, _) => QuickAdd(
                  book,
                  book.visits.firstOrNull,
                  key: ValueKey(book.visits.isEmpty ? 'empty-launcher' : 'active-launcher'),
                ),
              ),
            ),
          ),
        );
        final next = find.byTooltip('Bevestigen en volgende kaart');
        Future<void> press(Finder button) async {
          await t.tap(button);
          await t.pumpAndSettle();
        }

        await press(find.text('Score'));
        expect(find.byType(ReviewScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('empty-launcher'), skipOffstage: false), findsNothing);
        expect(find.byKey(const ValueKey('active-launcher'), skipOffstage: false), findsOneWidget);
        await press(find.byKey(const ValueKey('value-9')));
        await press(next);
        expect(book.cards.first.active!.outcome.total, 9);
        expect(book.cards.last.work.perPoint, isTrue);
        expect(book.cards.last.work.entries, isEmpty);
        await press(find.text('Totaal'));
        await t.enterText(find.byType(TextFormField).first, '87');
        await t.pumpAndSettle();
        await press(next);
        expect(book.cards.elementAt(1).active!.outcome.total, 87);
        final draft = book.cards.last.work;
        expect(draft.manual, isTrue);
        expect(draft.perPoint, isFalse);
        expect(draft.total, isEmpty);
        expect(draft.maximum, isEmpty);
        expect(draft.count, isEmpty);
        await press(find.text('Kaart'));
        final card = book.cards.last;
        card.work.spec.rule = Rule.rapid;
        card.work.marks.add(Mark());
        await book.save(card);
        await t.pumpAndSettle();
        await press(next);
        expect(book.visits, hasLength(1));
        expect(book.cards, hasLength(4));
        expect(book.cards.last.work.manual, isFalse);
        expect(book.cards.last.work.spec.rule.key, Rule.rapid.key);
        expect(book.cards.last.work.marks, isEmpty);
        expect(book.cards.last.work.maximum, isEmpty);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(book.cards, hasLength(3));
        for (final c in book.cards) {
          expect(c.revisions, hasLength(1));
          expect(c.visit, book.visits.single.id);
        }
        expect(find.byType(ReviewScreen), findsNothing);
      },
    );

    testWidgets('Unconfirmed edited points survive back navigation', (t) async {
      final visit = await book.newVisit();
      await journal(t);
      await t.tap(find.text('Score'));
      await t.pumpAndSettle();
      final sheet = book.cards.single;
      sheet.work.entries.add('9');
      sheet.work.perPoint = true;
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(book.visits.single, same(visit));
      expect(book.cards.single.work.entries, ['9']);
      expect(book.cards.single.active, isNull);
    });
    testWidgets('Existing photo hints stay hidden until analysis is enabled', (t) async {
      final v = await book.newVisit();
      final hash = 'a' * 64;
      final card = Sheet(
        v.id,
        Work(Spec(), photo: hash, status: PhotoState.blocked),
        photos: [hash],
        paper: {
          'photo': hash,
          'profile': Rule.precision.key,
          'flags': ['blur'],
        },
      );
      book.data.cards[card.id] = card;
      expect(book.photoAnalysisEnabled, isFalse);
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('nl'),
          supportedLocales: const [Locale('nl')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: VisitRow(book, v)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Voorstel'), findsNothing);
      await t.tap(find.byType(Thumbnail));
      await t.pumpAndSettle();
      expect(find.byType(VisitScreen), findsOneWidget);
      expect(find.textContaining('Voorstel'), findsNothing);
      expect(find.text('Onscherpte'), findsNothing);
      expect(find.text('Niet scorebaar'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
      card.filed = true;
      card.work.marks.add(Mark(sourceX: .25, sourceY: .5));
      expect(journalStatus(book, card), 'Punten bewaard');
      card.work.marks.clear();
      expect(journalStatus(book, card), 'Alleen foto');
      card.filed = false;
      book.prefs['experimental'] = true;
      book.publish();
      await t.pumpAndSettle();
      expect(find.textContaining('Voorstel'), findsOneWidget);
      expect(find.text('Onscherpte'), findsOneWidget);
      expect(find.text('Niet scorebaar'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('Closing notice expires even when it offers undo', (t) async {
      final v = await book.newVisit();
      await book.addManual(v);
      await journal(t);
      await t.tap(find.text('Beurt afsluiten'));
      await t.pumpAndSettle();
      expect(find.text('Ongedaan maken'), findsOneWidget);
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();
      expect(find.text('Ongedaan maken'), findsNothing);
      expect(v.closed, isTrue);
    });

    testWidgets('Closing notice never covers the next card', (t) async {
      final v = await book.newVisit();
      await book.addManual(v);
      await journal(t);
      await t.tap(find.text('Beurt afsluiten'));
      await t.pumpAndSettle();
      expect(find.text('Ongedaan maken'), findsOneWidget);
      await t.tap(find.text('Score'));
      await t.pumpAndSettle();
      expect(find.text('Per punt'), findsOneWidget);
      expect(find.text('Ongedaan maken'), findsNothing);
      expect(v.closed, isTrue);
    });

    testWidgets('Closing retains open cards, undo reopens, deletion requires confirmation', (
      t,
    ) async {
      final v = await book.newVisit();
      final start = v.startedAt;
      final c = await book.addManual(v);
      c.work.total = '93';
      await journal(t);
      await t.tap(find.text('Beurt afsluiten'));
      await t.pumpAndSettle();
      expect(v.closed, isTrue);
      expect(v.endedAt, isNotNull);
      expect(book.cards.single, same(c));
      await t.tap(find.text('Ongedaan maken'));
      await t.pumpAndSettle();
      expect(v.closed, isFalse);
      expect(v.startedAt, start);
      expect(v.endedAt, isNull);
      expect(v.pauseDuration, Duration.zero);
      await t.tap(find.text('Beurt openen'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Beurt verwijderen'));
      await t.pumpAndSettle();
      await t.tap(find.text('Annuleren'));
      await t.pumpAndSettle();
      expect(book.cards.single.work.total, '93');
      await t.tap(find.byTooltip('Beurt verwijderen'));
      await t.pumpAndSettle();
      await t.tap(find.text('Verwijderen'));
      await t.pumpAndSettle();
      expect(find.byType(VisitScreen), findsNothing);
      expect(book.visits, isEmpty);
    });
    testWidgets('Correcting duration across midnight, cancellation and blank times', (t) async {
      final v = await book.newVisit();
      final start = DateTime(2026, 12, 14, 23, 45);
      v.setTimes(start, start.add(const Duration(minutes: 5)));
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('nl'),
          supportedLocales: const [Locale('nl')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: VisitScreen(book, v),
        ),
      );
      await t.pumpAndSettle();
      Future<void> openTime() async {
        await t.tap(
          find.descendant(of: find.byType(VisitTime), matching: find.textContaining('23:45')),
        );
        await t.pumpAndSettle();
      }

      await openTime();
      await t.enterText(find.byType(TextFormField), '40');
      await t.pumpAndSettle();
      expect(find.textContaining('Eindigt op 15'), findsOneWidget);
      await t.tap(find.text('Bewaren'));
      await t.pumpAndSettle();
      expect(v.startedAt, start);
      expect(v.endedAt, DateTime(2026, 12, 15, 0, 25));
      expect(v.closed, isTrue);
      expect(find.textContaining('40 min'), findsOneWidget);
      for (final action in ['Annuleren', 'Bewaren']) {
        await openTime();
        await t.tap(find.text('Tijden wissen'));
        await t.pumpAndSettle();
        await t.tap(find.text(action));
        await t.pumpAndSettle();
        expect(v.startedAt, action == 'Bewaren' ? null : start);
        expect(v.closed, isTrue);
      }
      expect(find.text('Tijden invullen'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('Single thumbnail opens one card independently of the queue', (t) async {
      final v = await book.newVisit();
      final first = await book.addManual(v);
      first.work.total = '92';
      await book.addManual(v);
      await journal(t, scale: 2);
      final score = find.text('92');
      await t.ensureVisible(score);
      await t.pumpAndSettle();
      await t.tap(score);
      await t.pumpAndSettle();
      final screen = t.widget<ReviewScreen>(find.byType(ReviewScreen));
      expect(screen.steps, 1);
      expect(screen.card, same(first));
      expect(t.takeException(), isNull);
    });
  });
}
