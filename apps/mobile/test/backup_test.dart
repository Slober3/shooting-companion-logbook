import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:path/path.dart' as p;
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_logbook/detection/analysis.dart';
import 'package:shooting_companion_logbook/media/photos.dart';
import 'package:shooting_companion_logbook/backup/archive.dart';
import 'package:shooting_companion_photo_geometry/photo_geometry.dart' as g;

const password = 'offline-fixture-2026';
Future<Inventory> dummy(Logbook book) async {
  final raw = Inventory()..prefs.addAll({'theme': 'dark', 'experimental': false});
  final hashes = <String>[];
  for (int i = 0; i < 120; i++) {
    final file = File(p.join(book.root.path, 'fixture.png'));
    if (i == 0) {
      final rand = Random(1000);
      final raw = Uint8List.fromList(List.generate(760 * 540 * 3, (_) => rand.nextInt(256)));
      final im0 = im.Image.fromBytes(width: 760, height: 540, bytes: raw.buffer, numChannels: 3);
      await file.writeAsBytes(im.encodePng(im0));
      expect(await file.length(), greaterThan(1024 * 1024));
    } else {
      final pic = im.Image(width: 48, height: 64);
      im.fill(pic, color: im.ColorRgb8(i, 130, 165));
      await file.writeAsBytes(im.encodePng(pic));
    }
    final photo = await PhotoStore(book).stage(file);
    hashes.add(photo.hash);
    raw.photos[photo.hash] = photo;
  }
  for (int i = 0; i < 25; i++) {
    final v = Visit(
      date: DateTime(2026, 1, i + 1),
      place: 'Locatie $i',
      notes: 'Privé + "dubbel"\nLijn twee · € é 中',
    );
    raw.visits[v.id] = v;
    for (int j = 0; j < 4; j++) {
      final n = 4 * i + j;
      final r = n.isEven ? Rule.precision : Rule.rapid;
      final spec = Spec(rule: r, measure: '.22 LR', distance: '15');
      final w = Work(
        spec,
        manual: true,
        photo: hashes[n],
        note: 'regel 1\nregel 2',
        status: PhotoState.checked,
        maximum: '100',
        total: '${80 + n % 10}',
        count: '10',
      );
      final c = Sheet(v.id, w, photos: [hashes[n]]);
      if (n < 20) {
        w.reference = hashes[100 + n];
        c.photos.add(w.reference!);
      }
      if (n < 10) {
        w.maximum = '';
        w.status = PhotoState.waiting;
      } else if (n < 15) {
        w.status = PhotoState.uncertain;
        w.marks.add(Mark(choice: Choice.pending, reason: 'Mogelijke overlap'));
      } else {
        if (n.isEven) {
          w.manual = false;
          w.anchor = manualAlignment(w, const [
            g.NormalizedPoint(0, 0),
            g.NormalizedPoint(1, 0),
            g.NormalizedPoint(1, 1),
            g.NormalizedPoint(0, 1),
          ]);
          w.marks.add(Mark(x: 2, y: 2));
          w.record('toegevoegd', w.marks.first);
          w.trial = newId();
          c.attempts.add(
            Attempt(
              id: w.trial!,
              at: now(),
              photo: w.photo!,
              spec: spec,
              elapsed: 12,
              engine: 'fixture',
              issues: ['Reflectie'],
              marks: w.marks.map((m) => Mark.read(m.json())).toList(),
              anchor: w.anchor,
              proposal: calculateScore(w),
            ),
          );
        } else if (n < 30) {
          w.spec.rule = Rule.read({...r.json(), 'edition': 'Oud proefprofiel v2'});
          c.revisions.add(reviewed(w));
          w.total = '91';
          w.record('correctie');
        }
        final revision = reviewed(w);
        c.revisions.add(revision);
        c.work = revision.work.copy();
        c.dirty = false;
      }
      raw.cards[c.id] = c;
    }
  }
  raw.validate();
  return raw;
}

void main() {
  late Directory dir;
  late Logbook book;
  late Backup backup;
  late File archive;
  late Json existing, restored;
  Future<void> checkOriginal() async {
    await book.load();
    expect(book.data.json(), existing);
    expect(await book.media(book.data.photos.keys.single).exists(), isTrue);
  }

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('archive-test');
    final source = Logbook(Directory(p.join(dir.path, 'source')), background: false);
    await source.initialize();
    final data = await dummy(source);
    await source.replace(data);
    restored = await source.snapshot();
    archive = File(p.join(dir.path, 'test.sclog'));
    await Backup(source).create(archive, password);
    await source.close();
    book = Logbook(Directory(p.join(dir.path, 'destination')), background: false);
    await book.initialize();
    final v = await book.newVisit();
    final img = File(p.join(dir.path, 'blank.png'));
    await img.writeAsBytes(im.encodePng(im.Image(width: 32, height: 32)));
    await book.attach(v, await PhotoStore(book).stage(img));
    existing = await book.snapshot();
    backup = Backup(book);
  });
  tearDownAll(() async {
    await book.close();
    await dir.delete(recursive: true);
  });
  test('BKP-01 inspect verifies all records without changing the target', () async {
    final bytes = await archive.readAsBytes();
    expect(utf8.decode(bytes, allowMalformed: true), isNot(contains('Privé')));
    final check = await backup.inspectBackup(archive, password);
    expect(
      [check.visits, check.cards, check.photos, check.open, check.confirmed],
      [25, 100, 120, 15, 85],
    );
    await expectLater(backup.restoreBackup(check, confirmed: false), throwsFormatException);
    await check.discard();
    await checkOriginal();
  });
  test('BKP-02 wrong password, damaged media, truncation, appended bytes and wrong version all leave current book intact', () async {
    await expectLater(backup.inspectBackup(archive, 'verkeerd-wachtwoord'), throwsFormatException);
    final raw = await archive.readAsBytes();
    final bad = File(p.join(dir.path, 'bad.sclog'));
    for (final bytes in [
      Uint8List.fromList(raw)..[raw.length - 61] ^= 24,
      raw.sublist(0, raw.length - 1),
      [...raw, 0],
      Uint8List.fromList(raw)..[4] = 44,
    ]) {
      await bad.writeAsBytes(bytes);
      await expectLater(backup.inspectBackup(bad, password), throwsFormatException);
      await checkOriginal();
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('BKP-03 not enough room, original database and media unchanged', () async {
    final noSpace = Backup(book, space: () async => 100);
    await expectLater(noSpace.inspectBackup(archive, password), throwsFormatException);
    final target = book.temp('sclog');
    await expectLater(noSpace.create(target, password), throwsFormatException);
    expect(await target.exists(), isFalse);
    await checkOriginal();
  });
  test('BKP-04 injected failure before transaction commit rolls back data and new files', () async {
    final check = await backup.inspectBackup(archive, password);
    await expectLater(
      backup.restoreBackup(
        check,
        confirmed: true,
        beforeCommit: () => throw StateError('interrupted'),
      ),
      throwsStateError,
    );
    await checkOriginal();
    expect(await Directory(p.join(book.root.path, 'originals')).list().length, 1);
    expect(await Directory(p.join(book.root.path, 'exchange')).list().length, 0);
  });
  test('BKP-05 repeated restore, 25 visits, 100 cards, 120 originals, identical history', () async {
    for (int i = 0; i < 2; i++) {
      final check = await backup.inspectBackup(archive, password);
      await backup.restoreBackup(check, confirmed: true);
      await book.load();
      expect(book.data.json(), restored);
      expect(book.cards.where((c) => c.work.unresolved).length, 5);
      expect(book.cards.where((c) => c.active == null && !c.work.unresolved).length, 10);
      for (final photo in book.data.photos.values) {
        expect(await fileDigest(book.media(photo.hash)), photo.hash);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('BKP-06 source media tampering blocks export, orphan relation blocked', () async {
    final invalid = cloneJson(restored);
    invalid['cards'][0]['visit'] = 'nothing';
    expect(() => Inventory.read(invalid), throwsFormatException);
    final f = book.media(book.data.photos.keys.last);
    final bytes = await f.readAsBytes();
    bytes[bytes.length ~/ 2] ^= 127;
    await f.writeAsBytes(bytes);
    final target = book.temp('sclog');
    await expectLater(backup.create(target, password), throwsFormatException);
    expect(await target.exists(), isFalse);
  });
}
