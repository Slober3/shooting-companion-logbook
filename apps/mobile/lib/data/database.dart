import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../domain/models.dart';

/// All dynamic values are bound. Table names are fixed by these definitions.
/// Drift runs SQLite separately from the UI on the phone.
final class LogDatabase extends GeneratedDatabase {
  LogDatabase(File file, {bool background = true})
    : super(background ? NativeDatabase.createInBackground(file) : NativeDatabase(file));
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  static const tables = ['visits', 'photos', 'cards', 'preferences'];
  static const schema = [
    'CREATE TABLE visits (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    'CREATE TABLE photos (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    'CREATE TABLE cards (id TEXT PRIMARY KEY, parent TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE, payload TEXT NOT NULL)',
    'CREATE INDEX cards_parent ON cards(parent)',
    'CREATE TABLE preferences (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
  ];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      for (final sql in schema) {
        await customStatement(sql);
      }
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys=ON');
      await customStatement('PRAGMA synchronous=FULL');
    },
  );
  Future<List<Json>> read(String table) async {
    if (!tables.contains(table)) throw ArgumentError(table);
    final list = await customSelect('SELECT payload FROM $table ORDER BY rowid').get();
    return [for (final item in list) object(jsonDecode(item.read<String>('payload')))];
  }

  Future<void> put(String table, String id, Json data, {String? parent}) {
    if (!tables.contains(table)) throw ArgumentError(table);
    if (table == 'cards') {
      return customStatement(
        'INSERT INTO cards(id,parent,payload) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
        [id, parent, jsonEncode(data)],
      );
    }
    return customStatement(
      'INSERT INTO $table(id,payload) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
      [id, jsonEncode(data)],
    );
  }

  Future<void> remove(String table, String id) {
    if (!tables.contains(table)) throw ArgumentError(table);
    return customStatement('DELETE FROM $table WHERE id=?', [id]);
  }

  Future<void> putVisit(Visit visit) => put('visits', visit.id, visit.json());
  Future<void> putCard(Sheet c) => put('cards', c.id, c.json(), parent: c.visit);
  Future<void> putPhoto(Photo photo) => put('photos', photo.hash, photo.json());
  Future<void> pref(String key, Object? value) =>
      put('preferences', key, {'key': key, 'value': value});
}
