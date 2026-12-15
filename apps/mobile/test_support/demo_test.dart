// Optional, explicitly generated QA archive. No real files or production data.
// Run with flutter test test_support/demo_test.dart from apps/mobile.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/media/photos.dart';
import 'package:shooting_companion_logbook/backup/archive.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';

import 'fixture.dart';

void main() {
  test('Build a synthetic archive for release UI verification', () async {
    const password = 'Testlogboek2026';
    final output = File(p.join('build', 'demo', 'Voorbeeld.sclog'));
    await output.parent.create(recursive: true);
    final folder = await Directory.systemTemp.createTemp('demo-logboek');
    final book = Logbook(folder, background: false);
    try {
      await book.initialize();
      final store = PhotoStore(book);
      Future<Visit> addVisit(int day, {bool closed = true}) async {
        final v = await book.newVisit();
        v
          ..place = 'Sporthal Noord'
          ..date = DateTime(2026, 12, day)
          ..defaults = Spec(rule: Rule.precision, measure: '.22 LR', distance: '15')
          ..closed = closed;
        await book.saveVisit(v);
        return v;
      }

      for (final (day, total, maximum) in [(3, 42, 50), (10, 181, 200), (15, 88, 100)]) {
        final v = await addVisit(day);
        final picture = await fixture(folder, Rule.precision, offset: day);
        final f = await store.stage(picture);
        final card = await book.attach(v, f);
        card.storeCheck({
          'flags': [if (day == 3) 'edges'],
          'photo': f.hash,
          'profile': 'precision',
          'version': 1,
          'turns': 0,
          'at': now(),
        });
        card.work
          ..manual = true
          ..total = '$total'
          ..maximum = '$maximum'
          ..count = (maximum ~/ 10).toString()
          ..status = PhotoState.attachment
          ..note = 'Voorbeeld';
        await book.confirmCard(card, generation: card.generation);
      }
      final current = await addVisit(16, closed: false);
      current
        ..place = 'Sporthal Zuid'
        ..defaults = Spec(measure: Spec.mixed);
      await book.saveVisit(current);
      for (final profile in [Rule.precision, Rule.br50, Rule.rapid]) {
        final f = await store.stage(await fixture(folder, profile));
        final card = await book.attach(current, f);
        card.storeCheck({
          'flags': <String>[],
          'photo': f.hash,
          'profile': profile.key,
          'turns': 0,
          'version': 1,
          'at': now(),
        });
        if (profile.isBr) card.work.status = PhotoState.uncertain;
        await book.save(card);
      }
      expect(History(book.ordered, book.cards, Filter()).confirmed, hasLength(3));
      final backup = Backup(book);
      if (await output.exists()) {
        throw StateError('Move the earlier example before making a new one.');
      }
      await backup.create(output, password);
      final verified = await backup.inspectBackup(output, password);
      expect(verified.visits, 4);
      expect(verified.photos, 6);
      expect(verified.open, 3);
      await verified.discard();
    } finally {
      await book.close();
      await folder.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
