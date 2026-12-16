import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../domain/models.dart';
import '../data/logbook.dart';

const fileBridge = MethodChannel('app.shootingcompanion.logbook/files');
typedef DuplicateCheck = Future<bool> Function(String);
typedef OnImported = Future<void> Function(Sheet);

Future<String> fileDigest(File file) async => (await sha256.bind(file.openRead()).first).toString();

/// Portable decoder used for local tests. Android uses its platform codecs for
/// HEIC and downsampling before allocation, and keeps the original unmodified.
Future<Json> _readImage(
  String path,
  String thumb,
  String? normalized, {
  int turns = 0,
  bool probe = false,
}) async {
  if (Platform.isAndroid) {
    return object(
      await fileBridge.invokeMethod('prepare', {
        'source': path,
        'thumb': thumb,
        'normalized': normalized,
        'turns': turns,
        'probe': probe,
      }),
    );
  }
  return Isolate.run(() async {
    final bytes = await File(path).readAsBytes();
    im.Decoder.defaultMaxPixels = 64000000;
    final exif = bytes.length > 2 && bytes[0] == 255 && bytes[1] == 216
        ? im.decodeJpgExif(bytes)
        : null;
    final input = im.decodeImage(bytes, frame: 0);
    if (input == null) throw const FormatException('Geen leesbare afbeelding.');
    final orientation = exif?.imageIfd.orientation ?? input.exif.imageIfd.orientation ?? 1;
    final oriented = im.bakeOrientation(input);
    final preview = im.copyResize(oriented, width: math.min(320, oriented.width));
    await File(thumb).writeAsBytes(im.encodeJpg(preview, quality: 84), flush: true);
    if (normalized != null) {
      final rotated = turns == 0 ? oriented : im.copyRotate(oriented, angle: turns * 90);
      await File(normalized).writeAsBytes(im.encodeJpg(rotated, quality: 96), flush: true);
    }
    return <String, dynamic>{
      'w': oriented.width,
      'h': oriented.height,
      'orientation': orientation,
      'date': exif?.exifIfd[0x9003]?.toString(),
    };
  });
}

class PhotoStore {
  PhotoStore(this.book);
  final Logbook book;
  Future<Photo> inspect(File input, String hash, File thumb) async {
    final data = await _readImage(input.path, thumb.path, null);
    return Photo(
      hash,
      await input.length(),
      data['w'],
      data['h'],
      data['orientation'],
      now(),
      captured: data['date'],
    );
  }

  Future<Photo> stage(File input) async {
    if (!await input.exists()) throw const FormatException('De foto is niet lokaal beschikbaar.');
    final file = book.temp('part');
    try {
      await input.copy(file.path);
      final length = await file.length();
      if (length == 0) throw const FormatException('Leeg bestand.');
      final hash = await fileDigest(file);
      final dest = book.media(hash);
      final tempThumb = book.temp('part');
      try {
        final meta = await _readImage(file.path, tempThumb.path, null);
        if (!await dest.exists() || await fileDigest(dest) != hash) {
          await file.rename(dest.path);
        }
        await tempThumb.rename(book.media(hash, thumbnail: true).path);
        return Photo(
          hash,
          length,
          meta['w'],
          meta['h'],
          meta['orientation'],
          now(),
          captured: meta['date'],
        );
      } finally {
        if (await tempThumb.exists()) await tempThumb.delete();
      }
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  /// Never retain full-size derivatives for the entire print queue.
  Future<Json> checkPrint(String hash, int turns, Future<Json> Function(String) probe) async {
    final file = book.media(hash);
    if (await fileDigest(file) != hash) {
      throw const FormatException('De originele foto is beschadigd.');
    }
    final tmp = book.temp('part'), small = book.temp('part');
    try {
      await _readImage(file.path, small.path, tmp.path, turns: turns, probe: true);
      return await probe(tmp.path);
    } finally {
      for (final f in [tmp, small]) {
        if (await f.exists()) await f.delete();
      }
    }
  }

  Future<File> prepare(String hash, {bool normalized = true, int turns = 0}) async {
    final file = book.media(hash);
    final thumb = book.media(hash, thumbnail: true);
    final oriented = book.media(hash, normalized: true, turns: turns);
    if (!await file.exists()) throw const FormatException('De originele foto ontbreekt.');
    if (!await thumb.exists() || (normalized && !await oriented.exists())) {
      if (await fileDigest(file) != hash) {
        throw const FormatException('De originele foto is beschadigd.');
      }
      final tmp = book.temp('part'), small = book.temp('part');
      try {
        await _readImage(file.path, small.path, normalized ? tmp.path : null, turns: turns);
        await small.rename(thumb.path);
        if (normalized) await tmp.rename(oriented.path);
      } finally {
        for (final f in [tmp, small]) {
          if (await f.exists()) await f.delete();
        }
      }
    }
    return normalized ? oriented : thumb;
  }
}

class Intake {
  Intake(this.book, {ImagePicker? picker})
    : picker = picker ?? ImagePicker(),
      photos = PhotoStore(book);
  final Logbook book;
  final ImagePicker picker;
  final PhotoStore photos;
  static final _owner = Expando<Intake>();
  bool get busy => _owner[book] != null;
  set busy(bool value) {
    _owner[book] = value ? this : null;
  }

  Json? get pending => book.prefs['input'] == null ? null : object(book.prefs['input']);
  Future<void> start(Visit v, {Sheet? sheet, bool reference = false, bool camera = false}) async {
    if (pending != null) throw const FormatException('Rond de vorige fotoselectie eerst af.');
    await book.flush();
    await book.setPref('input', {
      'visit': v.id,
      'sheet': sheet?.id,
      'generation': sheet?.generation,
      'reference': reference,
      'camera': camera,
      if (camera && Platform.isAndroid) 'batch': newId(),
      'paths': <String>[],
      'index': 0,
      'errors': <String>[],
    });
  }

  Future<List<String>> choose(
    Visit v, {
    required bool camera,
    Sheet? sheet,
    bool reference = false,
    required DuplicateCheck duplicate,
    OnImported? onImported,
  }) async {
    if (busy) return [];
    busy = true;
    try {
      await start(v, sheet: sheet, camera: camera, reference: reference);
      List<XFile> files;
      try {
        if (camera && Platform.isAndroid) {
          final paths = await fileBridge.invokeListMethod<String>('capture', {
            'batch': pending!['batch'],
            'single': sheet != null,
          });
          files = [for (final path in paths ?? const <String>[]) XFile(path)];
        } else if (!camera && sheet == null) {
          files = await picker.pickMultiImage(requestFullMetadata: false);
        } else {
          final f = await picker.pickImage(
            source: camera ? ImageSource.camera : ImageSource.gallery,
            requestFullMetadata: false,
          );
          files = [?f];
        }
      } catch (_) {
        await book.setPref('input', null);
        throw const FormatException(
          'Camera of galerij kon niet openen. Probeer opnieuw of voer de score in.',
        );
      }
      return await importPhotos(
        files.map((f) => f.path).toList(),
        duplicate: duplicate,
        onImported: onImported,
      );
    } finally {
      busy = false;
    }
  }

  Future<List<String>> resume({required DuplicateCheck duplicate, OnImported? onImported}) async {
    final state = pending;
    if (state == null || busy) return [];
    busy = true;
    try {
      if ((state['paths'] as List).isEmpty) {
        if (state['batch'] is String) {
          final paths = await fileBridge.invokeListMethod<String>('readCapture', {
            'batch': state['batch'],
          });
          return await importPhotos(paths ?? [], duplicate: duplicate, onImported: onImported);
        }
        LostDataResponse lost;
        try {
          lost = await picker.retrieveLostData();
        } catch (_) {
          await book.setPref('input', null);
          return [
            'De vorige fotokeuze kon niet hersteld worden. Kies de ontbrekende foto opnieuw.',
          ];
        }
        final files = lost.files ?? [];
        if (files.isEmpty) {
          await book.setPref('input', null);
          return ['De camera of fotokeuze werd onderbroken. Voeg de ontbrekende foto opnieuw toe.'];
        }
        return await importPhotos(
          files.map((f) => f.path).toList(),
          duplicate: duplicate,
          onImported: onImported,
        );
      }
      return await importPhotos(null, duplicate: duplicate, onImported: onImported);
    } finally {
      busy = false;
    }
  }

  Future<List<String>> importPhotos(
    List<String>? selection, {
    required DuplicateCheck duplicate,
    OnImported? onImported,
  }) async {
    var state = cloneJson(pending!);
    final v = book.data.visits[state['visit']];
    final card = book.data.cards[state['sheet']];
    if (v == null || state['sheet'] != null && card == null) {
      await book.setPref('input', null);
      return ['De bijbehorende beurt of kaart ontbreekt.'];
    }
    if (selection != null) {
      state['paths'] = selection;
      await book.setPref('input', cloneJson(state));
    }
    final paths = List<String>.from(state['paths']);
    final errors = List<String>.from(state['errors']);
    for (int i = state['index']; i < paths.length; i++) {
      final next = {...state, 'index': i + 1};
      Photo? photo;
      try {
        photo = await photos.stage(File(paths[i]));
      } on PlatformException catch (e) {
        if (e.code == 'NO_SPACE') {
          throw const FormatException('Maak ruimte vrij en hervat de invoer.');
        }
      } on FileSystemException catch (e) {
        if ([28, 112].contains(e.osError?.errorCode)) rethrow;
      } catch (_) {
        /* Report this item and continue with the rest of the batch. */
      }
      if (photo == null) {
        errors.add('Foto ${i + 1} · ${p.basename(paths[i])} kan niet offline worden gelezen.');
        next['errors'] = List.of(errors);
        await book.setPref('input', next);
      } else if (card != null && state['reference'] == true && photo.hash == card.work.photo) {
        errors.add('Foto ${i + 1} is al de scorefoto. Kies een andere referentiefoto.');
        next['errors'] = List.of(errors);
        await book.setPref('input', next);
      } else if (card == null &&
          book.data.photos.containsKey(photo.hash) &&
          !await duplicate(photo.hash)) {
        await book.setPref('input', next);
      } else {
        try {
          final c = await book.attach(
            v,
            photo,
            expectedGeneration: state['generation'] as int?,
            sheet: card,
            reference: state['reference'],
            allowDuplicate: true,
            queuePrint: onImported != null && state['reference'] != true,
            remaining: next,
          );
          if (state['reference'] != true && onImported != null) await onImported(c);
        } on PhotoChanged catch (e) {
          errors.add(e.message);
          next['errors'] = List.of(errors);
          await book.setPref('input', next);
        }
      }
      state = next;
    }
    await book.setPref('input', null);
    final batch = state['batch'];
    if (batch is String && p.basename(batch) == batch && errors.isEmpty) {
      final dir = p.join(book.root.path, 'logbook-camera', batch);
      for (final path in paths) {
        if (p.dirname(path) != dir || !RegExp(r'^\d+\.jpg$').hasMatch(p.basename(path))) continue;
        final staged = File(path);
        try {
          final hash = await fileDigest(staged);
          if (book.data.photos.containsKey(hash) && await fileDigest(book.media(hash)) == hash) {
            await staged.delete();
          }
        } on FileSystemException {
          /* Already committed. Keep the extra copy if uncertain. */
        }
      }
    }
    return errors;
  }
}
