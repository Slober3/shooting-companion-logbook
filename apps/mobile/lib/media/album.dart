import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../data/logbook.dart';
import '../detection/paper.dart';
import 'photos.dart';

/// Discard invalid dates rather than allowing DateTime to roll them over.
DateTime? filenameDate(String name) {
  final match = RegExp(
    r'(?:^|[^0-9])((?:19|20)[0-9]{2})[-_]?([01][0-9])[-_]?([0-3][0-9])(?:[^0-9]|$)',
  ).firstMatch(name);
  if (match == null) return null;
  final day = '${match[1]}-${match[2]}-${match[3]}';
  final value = DateTime.tryParse(day);
  return value != null && dayKey(value) == day ? value : null;
}

class AlbumImage {
  AlbumImage(this.file, this.thumb, this.photo, this.date, this.dateSource);
  final File file, thumb;
  final Photo photo;
  final DateTime? date;
  final String dateSource;
  bool selected = true;
}

class Album {
  Album(this.book, this.folder, {this.missingDate});
  final Logbook book;
  final Directory folder;
  final images = <AlbumImage>[];
  int duplicates = 0, skipped = 0;
  DateTime? missingDate;
  Iterable<AlbumImage> get selection =>
      images.where((f) => f.selected && (f.date ?? missingDate) != null);
  Map<String, List<AlbumImage>> get groups {
    final groups = <String, List<AlbumImage>>{};
    for (final item in images) {
      final d = item.date ?? missingDate;
      (groups[d == null ? '' : dayKey(d)] ??= []).add(item);
    }
    return groups;
  }

  static Future<Album> inspect(Logbook book, File zip, {void Function(int, int)? progress}) async {
    final folder = Directory(book.temp('album').path);
    await folder.create();
    final album = Album(book, folder);
    try {
      final response = object(
        await fileBridge.invokeMethod('unpackPhotos', {'path': zip.path, 'folder': folder.path}),
      );
      final entries = rows(response['images'], object);
      album.skipped = response['skipped'];
      await album.inspectFiles(entries, progress: progress);
      return album;
    } on PlatformException catch (e) {
      await album.close();
      throw FormatException(
        e.code == 'NO_SPACE' ? 'Te weinig vrije opslagruimte.' : 'Geen leesbare foto-ZIP. Gebruik een onbeveiligd archief met maximaal 500 foto’s en 2 GiB uitgepakt.',
      );
    } catch (_) {
      await album.close();
      rethrow;
    }
  }

  Future<void> inspectFiles(List<Json> entries, {void Function(int, int)? progress}) async {
    final seen = book.data.photos.keys.toSet();
    for (final (i, entry) in entries.indexed) {
      final file = entry['file'] as String;
      if (!RegExp(r'^[0-9a-f-]{36}\.part$').hasMatch(file)) {
        throw const FormatException('Ongeldige tijdelijke foto.');
      }
      final input = File(p.join(folder.path, file));
      final hash = await fileDigest(input);
      if (!seen.add(hash)) {
        duplicates++;
        progress?.call(i + 1, entries.length);
        continue;
      }
      final thumb = File(p.join(folder.path, '${newId()}.part'));
      try {
        final photo = await PhotoStore(book).inspect(input, hash, thumb);
        final exif = captureTime(photo);
        final date = exif != null && exif.year >= 1900 && exif.year <= 2100 ? exif : null;
        final fallback = filenameDate(entry['name']);
        images.add(
          AlbumImage(
            input,
            thumb,
            photo,
            date ?? fallback,
            date != null
                ? 'Opnametijd'
                : fallback != null
                ? 'Bestandsnaam'
                : 'Geen datum',
          ),
        );
      } on PlatformException catch (e) {
        if (e.code == 'NO_SPACE') rethrow;
        skipped++;
      } on FileSystemException {
        rethrow;
      } catch (_) {
        skipped++;
      }
      progress?.call(i + 1, entries.length);
    }
    images.sort(
      (a, b) => (a.date?.toIso8601String() ?? '').compareTo(b.date?.toIso8601String() ?? ''),
    );
  }

  Future<List<Sheet>> commit({required bool confirmed, void Function()? beforeCommit}) async {
    if (!confirmed || selection.isEmpty) {
      throw const FormatException('Controleer de datums en kies minstens één afbeelding.');
    }
    final items = selection.toList(), batch = Inventory();
    final days = <String, Visit>{};
    final incoming = <File>[];
    try {
      for (final item in items) {
        final date = item.date ?? missingDate!;
        final day = dayKey(date);
        final v = days.putIfAbsent(
          day,
          () => Visit(
            date: date,
            closed: true,
            defaults: Spec(measure: Spec.mixed),
          ),
        );
        batch.visits[v.id] = v;
        final f = item.photo;
        if (book.data.photos.containsKey(f.hash) || await fileDigest(item.file) != f.hash) {
          throw const FormatException(
            'Een geselecteerde foto is gewijzigd. Open het archief opnieuw.',
          );
        }
        final file = book.media(f.hash);
        if (!await file.exists()) {
          await item.file.rename(file.path);
          incoming.add(file);
        } else if (await fileDigest(file) != f.hash) {
          throw const FormatException('Een lokaal origineel is beschadigd.');
        }
        final small = book.media(f.hash, thumbnail: true);
        if (!await small.exists()) {
          await item.thumb.rename(small.path);
          incoming.add(small);
        }
        batch.photos[f.hash] = f;
        final card = Sheet(
          v.id,
          Work(v.defaults.copy(), photo: f.hash, status: PhotoState.waiting),
          photos: [f.hash],
          inspecting: true,
        );
        card.work.record('foto uit ZIP · ${item.dateSource}');
        batch.cards[card.id] = card;
      }
      await book.appendAlbum(batch, beforeCommit: beforeCommit);
      return batch.cards.values.toList();
    } catch (_) {
      for (final f in incoming) {
        final hash = p.basename(f.path).split('.').first;
        if (!book.data.photos.containsKey(hash) && await f.exists()) await f.delete();
      }
      rethrow;
    }
  }

  Future<void> close() async {
    if (!await folder.exists()) return;
    await for (final f in folder.list(followLinks: false)) {
      if (f is File && RegExp(r'^[0-9a-f-]{36}\.part$').hasMatch(p.basename(f.path))) {
        await f.delete();
      }
    }
    await folder.delete();
  }
}
