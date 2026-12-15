import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as digest;
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../data/logbook.dart';
import '../domain/models.dart';
import '../media/photos.dart';

const _block = 512 * 1024, _tag = 16, _overhead = 5 + _tag, _headerLength = 29;
const _signature = [83, 67, 76, 71, 1]; // SCLG, version 1
const _metadata = 1, _media = 2, _end = 3;
const _invalid = 'De back-up is onvolledig of beschadigd.';
const _noSpace = 'Er is onvoldoende vrije ruimte voor een veilige kopie.';
const _reserve = 16 * 1024 * 1024;
const _maxRecord = 32 * 1024 * 1024;

Uint8List _uint32(int n) => (ByteData(4)..setUint32(0, n)).buffer.asUint8List();

Future<Uint8List> _exact(RandomAccessFile file, int n) async {
  if (n < 0 || n > _block) throw const FormatException(_invalid);
  final data = await file.read(n);
  if (data.length != n) throw const FormatException(_invalid);
  return data;
}

/// Each frame is independently authenticated. A fresh salt selects a new
/// per-archive key. A 64-bit random prefix and a strictly increasing 32-bit
/// counter form the GCM nonce. Include version, salt, prefix, ordinal, kind
/// and length in the AAD. An authenticated end marker is mandatory.
class _Frames {
  _Frames(this.file, this.header, this.key);
  final RandomAccessFile file;
  final List<int> header;
  final SecretKey key;
  final cipher = AesGcm.with256bits();
  int index = 0;
  static Future<_Frames> start(RandomAccessFile f, String password, {required bool writing}) async {
    late List<int> header;
    if (password.trim().isEmpty || writing && password.length < 10) {
      throw const FormatException('Kies een wachtwoord van minstens 10 tekens.');
    }
    if (writing) {
      final random = Random.secure();
      header = [..._signature, for (int i = 0; i < 24; i++) random.nextInt(256)];
      await f.writeFrom(header);
    } else {
      header = await _exact(f, _headerLength);
      for (int i = 0; i < _signature.length; i++) {
        if (header[i] != _signature[i]) {
          throw const FormatException(
            'Onbekend formaat of andere versie. Kies een .sclog-bestand.',
          );
        }
      }
    }
    final kdf = Argon2id(parallelism: 1, memory: 19 * 1024, iterations: 2, hashLength: 32);
    final key = await kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: header.sublist(5, 21),
    );
    return _Frames(f, header, key);
  }

  List<int> nonce() {
    if (index >= 0xffffffff) throw const FormatException('Het archief bevat te veel blokken.');
    return [...header.sublist(21), ..._uint32(index)];
  }

  Future<void> put(int kind, List<int> bytes) async {
    if (bytes.length > _block) throw const FormatException(_invalid);
    final prefix = [kind, ..._uint32(bytes.length)];
    final box = await cipher.encrypt(
      bytes,
      secretKey: key,
      nonce: nonce(),
      aad: [...header, ..._uint32(index), ...prefix],
    );
    await file.writeFrom(prefix);
    await file.writeFrom(box.cipherText);
    await file.writeFrom(box.mac.bytes);
    index++;
  }

  Future<List<int>> get(int kind, {int? exact}) async {
    final prefix = await _exact(file, 5);
    final n = ByteData.sublistView(prefix).getUint32(1);
    if (prefix.first != kind || exact != null && n != exact || n > _block || n == 0) {
      throw const FormatException(_invalid);
    }
    final sealed = SecretBox(
      await _exact(file, n),
      nonce: nonce(),
      mac: Mac(await _exact(file, _tag)),
    );
    try {
      final bytes = await cipher.decrypt(
        sealed,
        secretKey: key,
        aad: [...header, ..._uint32(index), ...prefix],
      );
      index++;
      return bytes;
    } on SecretBoxAuthenticationError {
      throw const FormatException('Wachtwoord onjuist of back-up beschadigd.');
    }
  }
}

class _HashSink implements Sink<digest.Digest> {
  late String value;
  @override
  void add(digest.Digest data) {
    value = data.toString();
  }

  @override
  void close() {}
}

Iterable<Json> _rows(Json inventory) sync* {
  final keys = ['visits', 'cards', 'photos'];
  yield {
    'schema': 1,
    'created': now(),
    'prefs': inventory['prefs'],
    for (final key in keys) key: (inventory[key] as List).length,
  };
  for (final key in keys) {
    for (final row in inventory[key] as List) {
      yield object(row);
    }
  }
}

/// Records may cross frames. Bound the partial record before parsing it.
class _MetadataReader {
  _MetadataReader(this.input);
  final _Frames input;
  List<int> bytes = [];
  int pos = 0, consumed = 0;
  Future<Json> row() async {
    final buffer = BytesBuilder(copy: false);
    while (true) {
      if (pos == bytes.length) {
        bytes = await input.get(_metadata);
        pos = 0;
        consumed += bytes.length;
      }
      final stop = bytes.indexOf(10, pos);
      final end = stop < 0 ? bytes.length : stop;
      if (buffer.length + end - pos > _maxRecord) throw const FormatException(_invalid);
      buffer.add(bytes.sublist(pos, end));
      pos = end;
      if (stop >= 0) {
        pos++;
        break;
      }
    }
    return object(jsonDecode(utf8.decode(buffer.takeBytes())));
  }
}

Future<void> _writeArchive(String root, Json raw, String target, String password, int? free) async {
  final photos = rows(raw['photos'], Photo.read);
  final content = photos.fold<int>(0, (n, f) => n + f.bytes);
  final blocks = photos.fold<int>(0, (n, f) => n + (f.bytes + _block - 1) ~/ _block);
  final minimum = content + blocks * _overhead + _headerLength + _reserve;
  if (free != null && free < minimum) throw const FormatException(_noSpace);
  final file = File(target);
  final out = await file.open(mode: FileMode.write);
  try {
    final frames = await _Frames.start(out, password, writing: true);
    final pending = BytesBuilder(copy: false);
    for (final item in _rows(raw)) {
      final row = utf8.encode('${jsonEncode(item)}\n');
      if (row.length > _maxRecord) {
        throw const FormatException('Te veel gegevens binnen één kaart voor archiefversie 1.');
      }
      int offset = 0;
      while (offset < row.length) {
        final n = min(_block - pending.length, row.length - offset);
        pending.add(Uint8List.sublistView(row, offset, offset + n));
        offset += n;
        if (pending.length == _block) await frames.put(_metadata, pending.takeBytes());
      }
    }
    if (pending.isNotEmpty) await frames.put(_metadata, pending.takeBytes());
    if (free != null && free < minimum + await out.position()) {
      throw const FormatException(_noSpace);
    }
    for (final photo in photos) {
      if (!isDigest(photo.hash)) throw const FormatException(_invalid);
      final source = File(p.join(root, 'originals', photo.hash));
      if (!await source.exists() || await source.length() != photo.bytes) {
        throw const FormatException(
          'Er ontbreekt een origineel. Er is geen volledige back-up gemaakt.',
        );
      }
      final sink = _HashSink();
      final hasher = digest.sha256.startChunkedConversion(sink);
      final input = await source.open();
      try {
        for (int left = photo.bytes; left > 0; left -= _block) {
          final part = await _exact(input, min(_block, left));
          hasher.add(part);
          await frames.put(_media, part);
        }
        hasher.close();
        if (sink.value != photo.hash || await input.readByte() != -1) {
          throw const FormatException('Een origineel is beschadigd.');
        }
      } finally {
        await input.close();
      }
    }
    await frames.put(_end, _signature);
    await out.flush();
  } finally {
    await out.close();
  }
}

Future<(Inventory, String)> _readArchive(
  String path,
  String stage,
  String password,
  int? free,
  int dbSize,
) async {
  final file = await File(path).open();
  try {
    final frames = await _Frames.start(file, password, writing: false);
    final reader = _MetadataReader(frames);
    final head = await reader.row();
    if (head['schema'] != 1 || head['prefs'] is! Map || head['prefs']['input'] != null) {
      throw const FormatException(_invalid);
    }
    final created = DateTime.parse(head['created']).toUtc().toIso8601String();
    final data = Inventory();
    data.prefs.addAll(object(head['prefs']));
    Future<void> readTable<T>(
      String name,
      Map<String, T> table,
      T Function(Json) parse,
      String Function(T) key,
    ) async {
      final count = head[name] as int;
      if (count < 0 || count > 1000000) throw const FormatException(_invalid);
      for (int i = 0; i < count; i++) {
        final item = parse(await reader.row());
        final id = key(item);
        if (id.isEmpty || table.containsKey(id)) throw const FormatException(_invalid);
        table[id] = item;
      }
    }

    await readTable('visits', data.visits, Visit.read, (v) => v.id);
    await readTable('cards', data.cards, Sheet.read, (c) => c.id);
    await readTable('photos', data.photos, Photo.read, (f) => f.hash);
    if (reader.pos != reader.bytes.length ||
        data.cards.values.any((c) => c.job != null || c.inspecting)) {
      throw const FormatException(_invalid);
    }
    data.validate();
    final total = data.photos.values.fold<int>(0, (n, f) => n + f.bytes);
    if (free != null && free < total + dbSize + reader.consumed * 2 + _reserve) {
      throw const FormatException(_noSpace);
    }
    for (final photo in data.photos.values) {
      final media = File(p.join(stage, photo.hash));
      final sink = _HashSink(), hasher = digest.sha256;
      final hash = hasher.startChunkedConversion(sink);
      final output = await media.open(mode: FileMode.write);
      try {
        for (int left = photo.bytes; left > 0; left -= _block) {
          final part = await frames.get(_media, exact: min(_block, left));
          hash.add(part);
          await output.writeFrom(part);
        }
        hash.close();
        await output.flush();
      } finally {
        await output.close();
      }
      if (sink.value != photo.hash) {
        throw const FormatException('Een foto heeft een afwijkende controlehash.');
      }
    }
    final end = await frames.get(_end, exact: _signature.length);
    if (end.join(',') != _signature.join(',') || await file.readByte() != -1) {
      throw const FormatException(_invalid);
    }
    return (data, created);
  } on TypeError {
    throw const FormatException(_invalid);
  } on ArgumentError {
    throw const FormatException(_invalid);
  } on StateError {
    throw const FormatException(_invalid);
  } finally {
    await file.close();
  }
}

Future<void> _discard(Directory stage) async {
  if (!await stage.exists()) return;
  await for (final child in stage.list(followLinks: false)) {
    if (child is File && isDigest(p.basename(child.path))) await child.delete();
  }
  await stage.delete();
}

class CheckedBackup {
  CheckedBackup._(this._data, this.created, this._stage);
  final Inventory _data;
  final String created;
  final Directory _stage;
  bool _used = false;
  int get visits => _data.visits.length;
  int get cards => _data.cards.length;
  int get photos => _data.photos.length;
  int get confirmed => _data.cards.values.where((c) => c.active != null).length;
  int get open => _data.cards.values.where((c) => c.open).length;
  Future<void> discard() async {
    _used = true;
    await _discard(_stage);
  }
}

class Backup {
  const Backup(this.book, {this.space});
  final Logbook book;
  final Future<int?> Function()? space;
  Future<int?> _available() async {
    if (space != null) return space!();
    if (!Platform.isAndroid) return null;
    return fileBridge.invokeMethod<int>('free');
  }

  void _stable() {
    if (book.prefs['input'] != null || book.cards.any((c) => c.job != null || c.inspecting)) {
      throw const FormatException('Wacht tot de foto’s zijn opgeslagen en verwerkt.');
    }
  }

  Future<void> create(File destination, String password) async {
    _stable();
    final data = await book.snapshot();
    object(data['prefs']).remove('input');
    final root = book.root.path;
    final path = destination.path;
    final free = await _available();
    final partial = File('$path.${newId()}.part');
    final temp = partial.path;
    try {
      await Isolate.run(() => _writeArchive(root, data, temp, password, free));
      if (await destination.exists()) {
        throw const FormatException(
          'Kies een nieuwe bestandsnaam om een oudere back-up te behouden.',
        );
      }
      await partial.rename(path);
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }

  Future<CheckedBackup> inspectBackup(File archive, String password) async {
    final stage = Directory(book.temp('restore').path);
    await stage.create();
    try {
      final path = archive.path, folder = stage.path;
      final free = await _available();
      final dbSize = await File(p.join(book.root.path, 'logbook.sqlite')).length();
      final (inventory, created) = await Isolate.run(
        () => _readArchive(path, folder, password, free, dbSize),
      );
      return CheckedBackup._(inventory, created, stage);
    } catch (_) {
      await _discard(stage);
      rethrow;
    }
  }

  Future<void> restoreBackup(
    CheckedBackup check, {
    required bool confirmed,
    void Function()? beforeCommit,
  }) async {
    if (!confirmed) throw const FormatException('Bevestig het herstel eerst.');
    if (check._used || p.dirname(check._stage.path) != p.join(book.root.path, 'exchange')) {
      throw const FormatException('Controleer de back-up opnieuw.');
    }
    check._used = true;
    final added = <File>[];
    try {
      _stable();
      await book.flush();
      final old = book.data;
      // Original files are immutable. Old references remain valid until SQLite
      // commits. Only new digests are promoted, in the same filesystem.
      for (final photo in check._data.photos.values) {
        final staged = File(p.join(check._stage.path, photo.hash));
        final dest = book.media(photo.hash);
        if (await fileDigest(staged) != photo.hash) {
          throw const FormatException('De tijdelijke kopie is beschadigd.');
        }
        if (await dest.exists() && await fileDigest(dest) == photo.hash) continue;
        if (!old.photos.containsKey(photo.hash)) added.add(dest);
        await staged.rename(dest.path);
      }
      _stable();
      await book.replace(check._data, beforeCommit: beforeCommit);
      for (final hash in old.photos.keys.where((h) => !check._data.photos.containsKey(h))) {
        for (final f in book.mediaCopies(hash)) {
          try {
            if (await f.exists()) await f.delete();
          } on FileSystemException {
            /* lifecycle cleanup */
          }
        }
      }
    } catch (_) {
      for (final file in added) {
        if (!book.data.photos.containsKey(p.basename(file.path)) && await file.exists()) {
          await file.delete();
        }
      }
      rethrow;
    } finally {
      try {
        await check.discard();
      } on FileSystemException {
        /* Reclaimed on startup. */
      }
    }
  }
}
