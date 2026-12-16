import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';

void main() {
  final start = DateTime(2026, 2, 4, 23, 55, 37, 921, 123);
  DateTime after(int minutes) => start.add(Duration(minutes: minutes));

  test('Old visits with no times stay unknown when closing and reopening', () {
    for (final closed in [true, false]) {
      final old = Visit(date: start, closed: closed).json();
      expect(old.keys, isNot(contains('startedAt')));
      final visit = Visit.read(old);
      visit.closed = !closed;
      expect(visit.closed, !closed);
      expect(visit.durationAt(start), isNull);
      expect(visit.startedAt, isNull);
      expect(visit.endedAt, isNull);
      expect(visit.pauseDuration, Duration.zero);
    }
  });

  test('Multiple interruptions spanning midnight survive a snapshot without double counting', () {
    final visit = Visit()
      ..setTimes(start, null)
      ..setClosedAt(true, after(10))
      ..setClosedAt(true, after(11));
    expect(visit.durationAt(after(18)), const Duration(minutes: 10));
    final copy = Visit.read(visit.json())
      ..setClosedAt(false, after(20))
      ..setClosedAt(false, after(22))
      ..setClosedAt(true, after(25))
      ..setClosedAt(false, after(30));
    expect(copy.startedAt, start);
    expect(copy.endedAt, isNull);
    expect(copy.pauseDuration, const Duration(minutes: 15));
    expect(copy.durationAt(after(31)), const Duration(minutes: 16));
    copy.setClosedAt(true, after(35));
    final saved = Visit.read(copy.json());
    expect(saved.date, DateTime(2026, 2, 4));
    expect(saved.closed, isTrue);
    expect(saved.endedAt, after(35));
    expect(saved.durationAt(after(60)), const Duration(minutes: 20));
    expect(saved.json(), copy.json());
  });

  test('Manual changes reset breaks, clearing times retains status and undo restores exactly', () {
    final visit = Visit()
      ..setTimes(start, after(10))
      ..setClosedAt(false, after(40));
    final original = Visit.read(visit.json());
    visit.setTimes(after(45), after(80));
    expect(visit.date, DateTime(2026, 2, 5));
    expect(visit.closed, isTrue);
    expect(visit.pauseDuration, Duration.zero);
    expect(visit.durationAt(after(90)), const Duration(minutes: 35));
    visit.setTimes(null, null);
    expect(visit.closed, isTrue);
    expect(visit.durationAt(after(90)), isNull);
    visit.restoreTiming(original);
    expect(visit.json(), original.json());
    expect(visit.durationAt(after(50)), const Duration(minutes: 20));
  });

  test('Only a change of calendar day clears the times of a backdated entry', () {
    final visit = Visit()..setTimes(start, null);
    visit.changeDate(DateTime(2026, 2, 4));
    expect(visit.startedAt, start);
    visit.changeDate(DateTime(2025, 12, 31, 16));
    expect(visit.date, DateTime(2025, 12, 31));
    expect(visit.closed, isFalse);
    expect(visit.durationAt(start), isNull);
    visit.closed = true;
    expect(visit.endedAt, isNull);
  });

  test('Clock reversal cannot make elapsed time negative. Invalid intervals are rejected', () {
    final visit = Visit()..setTimes(start, null);
    expect(visit.durationAt(after(-5)), Duration.zero);
    expect(() => visit.setTimes(start, after(-1)), throwsFormatException);
    expect(visit.closed, isFalse);
    expect(() => Visit.read(visit.json()..['pauseUs'] = -1), throwsFormatException);
    visit.setClosedAt(true, after(-1));
    expect(Visit.read(visit.json()).durationAt(after(5)), Duration.zero);
    expect(() => Visit.read(visit.json()..['pauseUs'] = 1), throwsFormatException);
  });

  test('A new visit starts locally and SQLite preserves running and stopped times', () async {
    final dir = await Directory.systemTemp.createTemp('timing-');
    final book = Logbook(dir, background: false);
    addTearDown(() async {
      await book.close();
      await dir.delete(recursive: true);
    });
    await book.initialize();
    final before = DateTime.now();
    final current = await book.newVisit();
    expect(current.startedAt!.isUtc, isFalse);
    expect(current.startedAt!.isBefore(before), isFalse);
    expect(current.startedAt!.isAfter(DateTime.now()), isFalse);
    await book.load();
    final running = book.visits.single;
    expect(running.json(), current.json());
    running
      ..setTimes(start, after(5))
      ..setClosedAt(false, after(15))
      ..setClosedAt(true, after(20));
    await book.saveVisit(running);
    await book.load();
    final stopped = book.visits.single;
    expect(stopped.json(), running.json());
    expect(stopped.durationAt(after(25)), const Duration(minutes: 10));
  });
}
