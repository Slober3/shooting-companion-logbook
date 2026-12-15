import 'dart:io';
import 'dart:typed_data';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:path/path.dart' as p;
import 'package:shooting_companion_logbook/data/logbook.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/media/photos.dart';
import 'package:shooting_companion_logbook/backup/archive.dart';

/// Explicitly opt in. Needs around 7 GiB of temporary disk and a few minutes.
/// PNG payloads are valid with additional, deterministic trailing bytes so
/// this measures streaming and byte fidelity, independent of codec speed.
void main() {
  const enabled = bool.fromEnvironment('LARGE_ARCHIVE');
  test(
    'BKP-07 2 GiB streaming restore on host',
    () async {
      final folder = await Directory.systemTemp.createTemp('sclg-load-');
      final source = Logbook(Directory(p.join(folder.path, 'one')), background: false);
      final target = Logbook(Directory(p.join(folder.path, 'two')), background: false);
      const pw = 'synthetic-example-long-pass';
      final clock = Stopwatch()..start();
      int peak = 0;
      void sample(String label) {
        peak = max(peak, ProcessInfo.maxRss);
        // ignore: avoid_print
        print('$label  ${clock.elapsed.inSeconds}s  peak RSS ${peak ~/ 1048576} MiB');
      }

      try {
        await source.initialize();
        await target.initialize();
        final v = await source.newVisit();
        final picture = File(p.join(folder.path, 'input.png'));
        final block = Uint8List(1024 * 1024);
        for (int i = 0; i < 32; i++) {
          final f = await picture.open(mode: FileMode.write);
          final pic = im.Image(width: 128, height: 128);
          im.fill(pic, color: im.ColorRgb8(60, i, 90));
          await f.writeFrom(im.encodePng(pic));
          block[0] = i;
          for (int j = 0; j < 64; j++) {
            block[1] = j;
            await f.writeFrom(block);
          }
          await f.close();
          final hash = await fileDigest(picture);
          final photo = Photo(hash, await picture.length(), 128, 128, 1, now());
          await picture.rename(source.media(hash).path);
          await source.attach(v, photo);
          if (i % 8 == 7) sample('Prepared ${i + 1}/32');
        }
        final out = File(p.join(folder.path, 'large.sclog'));
        await Backup(source).create(out, pw);
        expect(await out.length(), greaterThanOrEqualTo(2 * 1024 * 1024 * 1024));
        sample('Archived ${await out.length()} bytes');
        final checked = await Backup(target).inspectBackup(out, pw);
        expect(checked.photos, 32);
        sample('Authenticated');
        await Backup(target).restoreBackup(checked, confirmed: true);
        await target.load();
        expect(target.data.json(), source.data.json());
        sample('Committed');
        for (final f in target.data.photos.values) {
          expect(await fileDigest(target.media(f.hash)), f.hash);
        }
        sample('32/32 hashes verified');
      } finally {
        await source.close();
        await target.close();
        await folder.delete(recursive: true);
      }
    },
    skip: !enabled,
    timeout: const Timeout(Duration(hours: 2)),
  );
}
