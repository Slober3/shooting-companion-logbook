// Optional cross-platform check. Use only a synthetic export from demo_test.
// Copy Android's unchanged test export to build/demo/Terug.sclog before running.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/backup/archive.dart';
import 'package:shooting_companion_logbook/media/photos.dart';
import 'package:shooting_companion_logbook/reporting/reports.dart';

void main() {
  test('Android release → host with verified full inventory and original hashes', () async {
    const password = 'Testlogboek2026';
    final folder = await Directory.systemTemp.createTemp('roundtrip');
    final book = Logbook(folder, background: false);
    try {
      await book.initialize();
      final backup = Backup(book);
      Future<void> read(String name) async {
        final file = File(p.join('build', 'demo', name));
        final verified = await backup.inspectBackup(file, password);
        expect(verified.visits, 4);
        expect(verified.cards, 6);
        expect(verified.photos, 6);
        expect(verified.confirmed, 3);
        expect(verified.open, 3);
        await backup.restoreBackup(verified, confirmed: true);
        await book.load();
        final history = History(book.ordered, book.cards, Filter());
        final trend = calculateReports(history.entries).groups.values.single;
        expect(trend.total, 311);
        expect(trend.maximum, 350);
        for (final hash in book.data.photos.keys) {
          expect(await fileDigest(book.media(hash)), hash);
        }
      }

      await read('Voorbeeld.sclog');
      final expected = await book.snapshot();
      await book.delete(book.visits.last);
      expect(book.cards, hasLength(3));
      await read('Terug.sclog');
      expect(await book.snapshot(), expected);
    } finally {
      await book.close();
      await folder.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
