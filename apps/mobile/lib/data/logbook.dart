import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../domain/models.dart';
import '../domain/scoring.dart';
import 'database.dart';

class Inventory {
  final Map<String, Visit> visits = {};
  final Map<String, Sheet> cards = {};
  final Map<String, Photo> photos = {};
  final Json prefs = {};
  List<Sheet> forVisit(String id) => cards.values.where((c) => c.visit == id).toList();
  Set<String> get referenced => {for (final c in cards.values) ...c.photos};
  Json json() => {
    'visits': visits.values.map((v) => v.json()).toList(),
    'photos': photos.values.map((f) => f.json()).toList(),
    'cards': cards.values.map((c) => c.json()).toList(),
    'prefs': prefs,
  };
  Inventory();
  factory Inventory.read(Json j) {
    final inv = Inventory();
    void add<T>(Map<String, T> items, String key, T value) {
      if (key.isEmpty || items.containsKey(key)) {
        throw const FormatException('Lege of dubbele sleutel.');
      }
      items[key] = value;
    }

    for (final v in rows(j['visits'], Visit.read)) {
      add(inv.visits, v.id, v);
    }
    for (final f in rows(j['photos'], Photo.read)) {
      add(inv.photos, f.hash, f);
    }
    for (final c in rows(j['cards'], Sheet.read)) {
      add(inv.cards, c.id, c);
    }
    inv.prefs.addAll(object(j['prefs']));
    inv.validate();
    return inv;
  }
  void validate() {
    void check(bool valid) {
      if (!valid) throw const FormatException('De relaties in het archief zijn ongeldig.');
    }

    for (final f in photos.values) {
      check(isDigest(f.hash) && f.bytes > 0 && f.width > 0 && f.height > 0);
    }
    for (final c in cards.values) {
      check(
        visits.containsKey(c.visit) &&
            c.photos.every(photos.containsKey) &&
            c.photos.toSet().length == c.photos.length,
      );
      for (final paper in c.printChecks) {
        check(
          c.photos.contains(paper['photo']) &&
              paper['flags'] is List &&
              (paper['flags'] as List).every((flag) => flag is String) &&
              [0, 1, 2, 3].contains(paper['turns'] ?? 0),
        );
      }
      check(!c.filed || c.work.photo != null && c.active == null && c.job == null);
      check(c.attempts.map((t) => t.id).toSet().length == c.attempts.length);
      for (final t in c.attempts) {
        check(c.photos.contains(t.photo));
        t.proposal?.validate(br: t.spec.rule.isBr);
      }
      check(c.revisions.map((r) => r.id).toSet().length == c.revisions.length);
      for (final r in c.revisions) {
        r.outcome.validate(
          br: r.work.spec.rule.isBr,
          allowUnknownMaximum: r.work.allowsUnknownMaximum,
        );
      }
      for (final w in [c.work, ...c.revisions.map((r) => r.work)]) {
        check(
          w.entries.length <= 10000 &&
              w.entries.every((e) => RegExp(r'^(X|10|[0-9])$').hasMatch(e)),
        );
        check(w.turns >= 0 && w.turns <= 3 && (w.photo != null || w.turns == 0));
        check(
          (w.photo == null || c.photos.contains(w.photo)) &&
              (w.reference == null || c.photos.contains(w.reference)),
        );
        check(w.trial == null || c.attempts.any((t) => t.id == w.trial && t.photo == w.photo));
        check(w.marks.map((m) => m.id).toSet().length == w.marks.length);
        for (final m in w.marks) {
          check(m.count >= 1 && m.count <= 1000 && m.x.isFinite && m.y.isFinite);
          check(m.uncertaintyMm == null || (m.uncertaintyMm!.isFinite && m.uncertaintyMm! >= 0));
        }
        if (w.anchor != null) {
          final matrix = w.anchor!['matrix'] as List;
          check(
            w.photo != null &&
                w.aligned &&
                matrix.length == 9 &&
                matrix.every((n) => n is num && n.isFinite),
          );
          check((w.anchor!['corners'] as List).length == 4);
        }
      }
    }
    check(prefs['theme'] == null || ['system', 'dark', 'light'].contains(prefs['theme']));
    check(prefs['experimental'] == null || prefs['experimental'] is bool);
    check(prefs['recent'] == null || prefs['recent'] is bool);
    check(referenced.length == photos.length);
  }
}

bool isDigest(String v) => RegExp(r'^[0-9a-f]{64}$').hasMatch(v);

class PhotoChanged extends FormatException {
  const PhotoChanged()
    : super('De kaart werd tijdens het toevoegen gewijzigd. Kies de foto opnieuw.');
}

class Logbook extends ChangeNotifier {
  final Directory root;
  final LogDatabase db;
  Logbook(this.root, {bool background = true})
    : db = LogDatabase(File(p.join(root.path, 'logbook.sqlite')), background: background);
  Inventory data = Inventory();
  Iterable<Visit> get visits => data.visits.values;
  Iterable<Sheet> get cards => data.cards.values;
  Json get prefs => data.prefs;
  bool get photoAnalysisEnabled => prefs['experimental'] == true;
  Json get _quick => prefs['quick'] is Map ? object(prefs['quick']) : {};
  Rule? get preferredRule => Rule.builtIn.where((r) => r.key == _quick['rule']).firstOrNull;
  String get preferredDistance {
    final d = _quick['distance'];
    return d is String && Spec(distance: d).meters != null ? d : '';
  }

  List<Sheet> forVisit(String id) => data.forVisit(id);
  List<Visit> get ordered => visits.toList()
    ..sort((a, b) {
      final d = b.date.compareTo(a.date);
      return d != 0 ? d : b.created.compareTo(a.created);
    });
  Visit? get recent => visits.lastOrNull;
  String? get error =>
      _failures.isEmpty ? null : 'Nog niet opgeslagen. Controleer de vrije ruimte.';
  final Map<String, Future<void> Function()> _failures = {};
  Future<void> _tail = Future.value();
  Future<T> serial<T>(Future<T> Function() task) {
    final next = _tail.then((_) => task());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<void> flush() async {
    await _tail;
    if (_failures.isNotEmpty) {
      throw const FormatException('Wijzigingen zijn nog niet veilig opgeslagen.');
    }
  }

  bool _closed = false;
  void publish() {
    if (!_closed) notifyListeners();
  }

  Future<void> close() async {
    await _tail;
    _closed = true;
    await db.close();
    dispose();
  }

  File media(String hash, {bool thumbnail = false, bool normalized = false, int turns = 0}) {
    if (!isDigest(hash)) throw const FormatException('Ongeldige fotoverwijzing.');
    if (turns < 0 || turns > 3) throw const FormatException('Ongeldige draaiing.');
    return File(
      p.join(
        root.path,
        thumbnail || normalized ? 'cache' : 'originals',
        thumbnail
            ? '$hash.small.jpg'
            : normalized
            ? '$hash${turns == 0 ? '' : '.$turns'}.normal.jpg'
            : hash,
      ),
    );
  }

  Iterable<File> mediaCopies(String hash) => [
    media(hash),
    media(hash, thumbnail: true),
    for (int i = 0; i < 4; i++) media(hash, normalized: true, turns: i),
  ];
  File temp(String extension) => File(p.join(root.path, 'exchange', '${newId()}.$extension'));
  Future<void> initialize() async {
    for (final name in ['originals', 'cache', 'exchange']) {
      await Directory(p.join(root.path, name)).create(recursive: true);
    }
    await load();
    await _recoverTemporaryFiles();
  }

  /// Only generated names in this app's own directories are eligible.
  /// Failures here must never prevent access to the primary database.
  Future<void> _recoverTemporaryFiles() async {
    final temporary = RegExp(
      r'^[a-f0-9-]{36}\.(?:csv|sclog|zip|part|restore|album|sclog\.[a-f0-9-]{36}\.part)$',
    );
    try {
      await for (final item in Directory(p.join(root.path, 'exchange')).list(followLinks: false)) {
        final name = p.basename(item.path);
        if (!temporary.hasMatch(name)) continue;
        if (item is File) await item.delete();
        if (item is Directory && (name.endsWith('.restore') || name.endsWith('.album'))) {
          await for (final f in item.list(followLinks: false)) {
            if (f is File &&
                (isDigest(p.basename(f.path)) || temporary.hasMatch(p.basename(f.path)))) {
              await f.delete();
            }
          }
          await item.delete();
        }
      }
      // Never infer that an unreferenced original can be deleted on startup.
    } on FileSystemException {
      /* retry on next open */
    }
  }

  Future<void> load() async {
    final loaded = Inventory.read({
      'visits': await db.read('visits'),
      'photos': await db.read('photos'),
      'cards': await db.read('cards'),
      'prefs': {for (final row in await db.read('preferences')) row['key'] as String: row['value']},
    });
    data = loaded;
    publish();
  }

  /// Queue immutable snapshots in edit order. A failed autosave stays retryable.
  Future<void> _save(String key, Future<void> Function() write) => serial(() async {
    try {
      await write();
      _failures.remove(key);
    } catch (_) {
      _failures[key] = write;
    }
    publish();
  });
  Future<void> retry() async {
    for (final e in _failures.entries.toList()) {
      await _save(e.key, e.value);
    }
    await flush();
  }

  Future<void> saveVisit(Visit v) {
    final payload = v.json();
    data.visits[v.id] = v;
    return _save(v.id, () => db.put('visits', v.id, payload));
  }

  Future<Visit> newVisit() async {
    final last = prefs['recent'] == false ? null : recent;
    final v = Visit(place: last?.place ?? '', defaults: last?.defaults.copy())
      ..setTimes(DateTime.now(), null);
    // Unknown historic photos must never inherit an automatic measurement
    // choice from a different visit without an explicit decision.
    if (v.defaults.measure == '.22 LR') v.defaults.measure = '';
    // Visit defaults never silently promote a suggestion into a measured
    // distance. Only an explicit preference is applied to a different day.
    v.defaults.distance = preferredDistance;
    v.defaults.expected = '';
    if (preferredRule != null) v.defaults.rule = preferredRule!;
    await saveVisit(v);
    return v;
  }

  Future<void> setPref(String key, Object? value) => serial(() async {
    await db.pref(key, value);
    data.prefs[key] = value;
    publish();
  });
  Future<void> save(Sheet sheet, {bool edited = true}) {
    if (data.cards[sheet.id] != sheet) throw StateError('Kaart is niet langer actief.');
    if (edited) sheet.touch();
    final payload = cloneJson(sheet.json());
    return _save(sheet.id, () => db.put('cards', sheet.id, payload, parent: sheet.visit));
  }

  Rule defaultDiagram(Visit v) {
    final chosen = v.defaults.rule;
    final fallback = chosen.supported ? chosen : Rule.precision;
    if (chosen.supported) return chosen;
    if (preferredRule != null) return preferredRule!;
    if (prefs['recent'] == false) return fallback;
    final saved = cards
        .where(
          (c) =>
              c.visit == v.id &&
              !c.work.manual &&
              c.work.spec.measurable &&
              c.work.photo == null &&
              c.work.marks.isNotEmpty,
        )
        .lastOrNull;
    if (saved != null) return saved.work.spec.rule;
    return cards
            .where(
              (c) =>
                  !c.work.manual &&
                  c.work.spec.measurable &&
                  c.work.photo == null &&
                  c.work.marks.isNotEmpty,
            )
            .lastOrNull
            ?.work
            .spec
            .rule ??
        fallback;
  }

  Future<Sheet> addManual(Visit v, {bool manual = true, bool perPoint = false, Revision? repeat}) =>
      serial(() async {
        if (!data.visits.containsKey(v.id)) throw const FormatException('De beurt ontbreekt.');
        final spec = repeat?.work.spec.copy() ?? v.defaults.copy();
        if (!manual && repeat == null) spec.rule = defaultDiagram(v);
        final c = Sheet(
          v.id,
          Work(
            spec,
            manual: manual,
            perPoint: manual && perPoint,
            maximum: repeat?.outcome.maximum?.toString() ?? '',
          ),
        );
        await db.putCard(c);
        data.cards[c.id] = c;
        publish();
        return c;
      });
  Spec? completedDefaults(Visit v, Sheet c) {
    if (c.visit != v.id ||
        c.active != null ||
        c.job != null ||
        c.inspecting ||
        c.filed ||
        c.work.manual ||
        c.work.photo == null ||
        c.work.status != PhotoState.waiting ||
        c.attempts.isNotEmpty ||
        c.work.anchor != null ||
        c.work.marks.isNotEmpty ||
        c.work.trial != null) {
      return null;
    }
    final s = c.work.spec.copy(), d = v.defaults;
    bool changed = false;
    if (!s.rule.known && d.rule.known) {
      s.rule = d.rule;
      changed = true;
    }
    if (c.paperInfo?['profile'] != null &&
        c.paperInfo!['profile'] != '' &&
        s.rule.known &&
        s.rule.key != c.paperInfo!['profile']) {
      return null;
    }
    if (s.rule.known && d.rule.known && s.rule.version != d.rule.version) return null;
    if (s.measure.isEmpty && d.measure.isNotEmpty) {
      s.measure = d.measure;
      changed = true;
    }
    if (s.distance.isEmpty && d.meters != null) {
      s.distance = d.distance;
      changed = true;
    }
    if (s.discipline.isEmpty && d.discipline.isNotEmpty) {
      s.discipline = d.discipline;
      changed = true;
    }
    return changed ? s : null;
  }

  Future<List<Sheet>> completeDefaults(Visit v) => serial(() async {
    if (v.closed || !identical(data.visits[v.id], v) || prefs['input'] != null) {
      throw const FormatException('Rond de fotokeuze eerst af en open de beurt.');
    }
    final updates = <(Sheet, Sheet)>[];
    for (final c in forVisit(v.id)) {
      final spec = completedDefaults(v, c);
      if (spec == null) continue;
      final copy = Sheet.read(cloneJson(c.json()));
      copy.work.spec = spec;
      copy.work.record('lege velden aangevuld');
      copy.touch();
      updates.add((c, copy));
    }
    await db.transaction(() async {
      for (final pair in updates) {
        await db.putCard(pair.$2);
      }
      if (updates.any((p) => p.$1.generation + 1 != p.$2.generation)) {
        throw const FormatException('De kaarten zijn gewijzigd. Controleer je selectie.');
      }
    });
    for (final (original, updated) in updates) {
      original.work = updated.work;
      original.touch();
    }
    publish();
    return [for (final p in updates) p.$1];
  });
  Future<Sheet> attach(
    Visit v,
    Photo photo, {
    Sheet? sheet,
    bool reference = false,
    bool allowDuplicate = false,
    bool queuePrint = false,
    int? expectedGeneration,
    Json? remaining,
  }) => serial(() async {
    if (!data.visits.containsKey(v.id) || sheet != null && data.cards[sheet.id] != sheet) {
      throw const FormatException('De kaart of beurt bestaat niet meer.');
    }
    if (sheet == null && !allowDuplicate && data.photos.containsKey(photo.hash)) {
      throw const FormatException('Deze foto is al geregistreerd.');
    }
    final original = sheet ?? Sheet(v.id, Work(v.defaults.copy()));
    final before = expectedGeneration ?? original.generation;
    void verify() {
      if (original.generation != before) throw const PhotoChanged();
    }

    verify();
    final next = Sheet.read(cloneJson(original.json()));
    if (!next.photos.contains(photo.hash)) next.photos.add(photo.hash);
    if (reference) {
      if (next.work.photo == photo.hash) throw const FormatException('Dit is al de scorefoto.');
      next.work.reference = photo.hash;
    } else {
      next.work.setPhoto(photo.hash);
      // Commit the pending check together with the file and picker cursor.
      // A process exit before the completion callback must remain resumable.
      if (queuePrint) next.inspecting = true;
    }
    next.touch();
    final stored = data.photos[photo.hash] ?? photo;
    await db.transaction(() async {
      await db.putPhoto(stored);
      await db.putCard(next);
      if (remaining != null) await db.pref('input', remaining);
      verify();
    });
    if (remaining != null) data.prefs['input'] = remaining;
    data.photos[photo.hash] = stored;
    _failures.remove(original.id);
    original.photos
      ..clear()
      ..addAll(next.photos);
    original.inspecting = next.inspecting;
    original.work = next.work;
    original.dirty = true;
    original.deferred = false;
    original.filed = false;
    original.generation = next.generation;
    original.job = null;
    data.cards[original.id] = original;
    publish();
    return original;
  });
  Future<void> linkAsExtra(Sheet source, Sheet keep) => serial(() async {
    if (source == keep ||
        source.visit != keep.visit ||
        !source.untouchedPhoto ||
        source.inspecting ||
        !identical(data.cards[source.id], source) ||
        !identical(data.cards[keep.id], keep) ||
        source.photos.length != 1 ||
        keep.job != null ||
        keep.inspecting ||
        prefs['input'] != null) {
      throw const FormatException(
        'Alleen een losse, onbewerkte foto uit dezelfde beurt kan worden gekoppeld.',
      );
    }
    final copy = Sheet.read(cloneJson(keep.json()));
    final hash = source.work.photo!;
    if (!copy.photos.contains(hash)) copy.photos.add(hash);
    final before = source.generation;
    await db.transaction(() async {
      await db.putCard(copy);
      await db.remove('cards', source.id);
      if (copy.generation != keep.generation ||
          before != source.generation ||
          !source.untouchedPhoto) {
        throw const FormatException('De kaart is ondertussen gewijzigd.');
      }
    });
    keep.photos
      ..clear()
      ..addAll(copy.photos);
    data.cards.remove(source.id);
    _failures.remove(source.id);
    publish();
  });

  /// Apply the exact preview, or nothing if the selection is stale. The
  /// returned versions allow a later undo without reverting newer user work.
  Future<Map<Sheet, int>> setPhotoSelection(Map<Sheet, int> preview, {required bool filed}) {
    final versions = Map<Sheet, int>.of(preview);
    return serial(() async {
      if (_failures.isNotEmpty || prefs['input'] != null) {
        throw const FormatException('Rond de andere invoer eerst af.');
      }
      void verify() {
        for (final entry in versions.entries) {
          final c = entry.key;
          if (!identical(data.cards[c.id], c) ||
              c.generation != entry.value ||
              !(filed ? c.canFileTogether : c.canReopenTogether)) {
            throw const FormatException('De selectie is gewijzigd. Bekijk de kaarten opnieuw.');
          }
        }
      }

      verify();
      final edits = <Sheet, Sheet>{};
      for (final c in versions.keys) {
        final next = Sheet.read(cloneJson(c.json()));
        next.generation++;
        next.filed = filed;
        next.work.record(filed ? 'alleen foto bewaard' : 'foto heropend');
        edits[c] = next;
      }
      await db.transaction(() async {
        for (final next in edits.values) {
          await db.putCard(next);
        }
        verify();
      });
      for (final c in versions.keys) {
        final next = edits[c]!;
        c.generation = next.generation;
        c.filed = filed;
        c.work.log.add(next.work.log.last);
      }
      publish();
      return {for (final c in versions.keys) c: c.generation};
    });
  }

  Future<void> savePositions(Sheet c) async {
    final w = c.work;
    if (data.cards[c.id] != c ||
        c.filed ||
        c.active != null ||
        c.job != null ||
        w.manual ||
        w.photo == null ||
        w.aligned ||
        w.unresolved ||
        w.accepted.isEmpty ||
        w.accepted.any(
          (m) => m.miss || ![m.sourceX, m.sourceY].every((n) => n != null && n >= 0 && n <= 1),
        )) {
      throw const FormatException('Controleer eerst de punten op de foto.');
    }
    w.status = PhotoState.checked;
    w.record('punten zonder score bewaard');
    c.touch();
    c.filed = true;
    await save(c, edited: false);
    await flush();
  }

  Future<void> filePhoto(Sheet c, {required bool filed}) async {
    if (c.work.photo == null ||
        c.active != null ||
        c.job != null ||
        c.work.manual ||
        filed && c.work.marks.isNotEmpty ||
        filed && c.work.total.isNotEmpty ||
        filed && c.work.entries.isNotEmpty ||
        c.work.status == PhotoState.uncertain) {
      throw const FormatException(
        'Laat een kaart met een beoordeling open of bevestig het resultaat.',
      );
    }
    c.touch();
    c.filed = filed;
    c.work.record(filed ? 'alleen foto bewaard' : 'foto heropend');
    await save(c, edited: false);
    await flush();
  }

  Future<Revision> confirmCard(Sheet c, {required int generation}) => serial(() async {
    if (data.cards[c.id] != c || c.generation != generation || c.job != null || c.filed) {
      throw const FormatException('De kaart is gewijzigd. Controleer de laatste versie.');
    }
    if (!c.dirty && c.active != null) return c.active!;
    final r = reviewed(c.work);
    final next = Sheet.read(cloneJson(c.json()));
    next.revisions.add(r);
    next.work = r.work.copy();
    next.dirty = false;
    next.deferred = false;
    next.generation++;
    await db.transaction(() async {
      await db.putCard(next);
      if (c.generation != generation) {
        throw const FormatException('Er is ondertussen een nieuwere wijziging.');
      }
    });
    c.revisions.add(r);
    c.work = next.work;
    c.dirty = false;
    c.deferred = false;
    c.generation++;
    _failures.remove(c.id);
    publish();
    return r;
  });

  Future<void> delete(Visit v, {Sheet? only}) => serial(() async {
    if (!identical(data.visits[v.id], v) ||
        (only != null && !identical(data.cards[only.id], only))) {
      throw const FormatException('Deze registratie is intussen gewijzigd.');
    }
    if (only != null && only.visit != v.id) throw ArgumentError('Andere beurt');
    final gone = only == null ? forVisit(v.id) : [only];
    final ids = gone.map((c) => c.id).toSet();
    final keep = {for (final c in cards.where((c) => !ids.contains(c.id))) ...c.photos};
    final unused = {for (final c in gone) ...c.photos}..removeAll(keep);
    await db.transaction(() async {
      if (only == null) {
        await db.remove('visits', v.id);
      } else {
        await db.remove('cards', only.id);
      }
      for (final hash in unused) {
        await db.remove('photos', hash);
      }
    });
    if (only == null) {
      data.visits.remove(v.id);
      _failures.remove(v.id);
    }
    for (final id in ids) {
      data.cards.remove(id);
      _failures.remove(id);
    }
    for (final hash in unused) {
      data.photos.remove(hash);
      for (final f in mediaCopies(hash)) {
        try {
          if (await f.exists()) await f.delete();
        } on FileSystemException {
          /* retry cleanup on a later pass */
        }
      }
    }
    publish();
  });

  /// Detach one image. Keep sources referenced by confirmed results and
  /// earlier reviews so corrections and backups remain reproducible.
  Future<bool> removePhoto(Sheet card, String hash) => serial(() async {
    if (!identical(data.cards[card.id], card) ||
        !card.photos.contains(hash) ||
        card.job != null ||
        card.inspecting ||
        prefs['input'] != null) {
      throw const FormatException('Rond de fotocontrole eerst af.');
    }
    final archived =
        card.attempts.any((a) => a.photo == hash) ||
        card.revisions.any((r) => r.work.photo == hash || r.work.reference == hash);
    final before = card.generation;
    final next = Sheet.read(cloneJson(card.json()));
    if (next.work.photo == hash) {
      next.work.photo = null;
      next.work.turns = 0;
      next.work.resetPositions();
      next.work.manual = true;
      if (next.work.total.isEmpty) next.work.perPoint = true;
    }
    if (next.work.reference == hash) next.work.reference = null;
    if (!archived) {
      next.photos.remove(hash);
      next.olderChecks.removeWhere((p) => p['photo'] == hash);
      if (next.paper?['photo'] == hash) next.paper = null;
    }
    final keepFiled = card.filed && next.work.photo != null;
    next.work.record('foto losgekoppeld');
    next.touch();
    next.filed = keepFiled;
    final unused = !archived && !cards.any((s) => s != card && s.photos.contains(hash));
    await db.transaction(() async {
      await db.putCard(next);
      if (unused) await db.remove('photos', hash);
      if (card.generation != before) {
        throw const FormatException('Deze kaart is inmiddels gewijzigd.');
      }
    });
    card.work = next.work;
    card.touch();
    card.filed = keepFiled;
    card.photos
      ..clear()
      ..addAll(next.photos);
    card.olderChecks
      ..clear()
      ..addAll(next.olderChecks);
    card.paper = next.paper;
    _failures.remove(card.id);
    if (unused) {
      data.photos.remove(hash);
      for (final f in mediaCopies(hash)) {
        try {
          if (await f.exists()) await f.delete();
        } on FileSystemException {
          /* cache cleanup */
        }
      }
    }
    publish();
    return archived;
  });

  Future<Json> snapshot() => serial(() async {
    if (_failures.isNotEmpty) throw const FormatException('Sla de laatste wijzigingen eerst op.');
    return cloneJson(data.json());
  });
  Future<void> appendAlbum(Inventory batch, {VoidCallback? beforeCommit}) => serial(() async {
    batch.validate();
    if (batch.visits.keys.any(data.visits.containsKey) ||
        batch.cards.keys.any(data.cards.containsKey) ||
        batch.photos.keys.any(data.photos.containsKey) ||
        batch.prefs.isNotEmpty) {
      throw const FormatException('Het logboek is gewijzigd. Controleer het archief opnieuw.');
    }
    if (_failures.isNotEmpty || prefs['input'] != null) {
      throw const FormatException('Rond de andere invoer eerst af.');
    }
    await db.transaction(() async {
      for (final v in batch.visits.values) {
        await db.putVisit(v);
      }
      for (final f in batch.photos.values) {
        await db.putPhoto(f);
      }
      for (final c in batch.cards.values) {
        await db.putCard(c);
      }
      beforeCommit?.call();
    });
    data.visits.addAll(batch.visits);
    data.photos.addAll(batch.photos);
    data.cards.addAll(batch.cards);
    publish();
  });

  /// Original files are immutable and content-addressed. Only references switch
  /// during this transaction. A rollback therefore needs no filesystem undo.
  Future<void> replace(Inventory verified, {VoidCallback? beforeCommit}) => serial(() async {
    verified.validate();
    if (_failures.isNotEmpty) throw const FormatException('Los de opslagfout eerst op.');
    if (cards.any((c) => c.job != null || c.inspecting)) {
      throw const FormatException('Wacht tot de fotocontrole is afgerond.');
    }
    await db.transaction(() async {
      for (final table in ['cards', 'visits', 'photos', 'preferences']) {
        await db.customStatement('DELETE FROM $table');
      }
      for (final v in verified.visits.values) {
        await db.putVisit(v);
      }
      for (final f in verified.photos.values) {
        await db.putPhoto(f);
      }
      for (final c in verified.cards.values) {
        await db.putCard(c);
      }
      for (final e in verified.prefs.entries) {
        await db.pref(e.key, e.value);
      }
      beforeCommit?.call();
    });
    data = verified;
    publish();
  });
}

String readableError(Object e) => e is FormatException
    ? e.message
    : e is FileSystemException
    ? 'Bestand niet beschikbaar of onvoldoende opslagruimte.'
    : 'Dit is niet gelukt. Controleer de invoer en probeer opnieuw.';
