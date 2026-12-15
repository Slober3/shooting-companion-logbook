import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:shooting_companion_domain/domain.dart';

import 'profile.dart';
export 'profile.dart';

String newId() => const Uuid().v4();
String now() => DateTime.now().toUtc().toIso8601String();
String dayKey(DateTime value) => value.toIso8601String().substring(0, 10);

class Visit {
  Visit({
    String? id,
    DateTime? date,
    this.place = '',
    this.notes = '',
    Spec? defaults,
    this.closed = false,
    String? created,
  }) : id = id ?? newId(),
       date = DateTime.parse(dayKey(date ?? DateTime.now())),
       defaults = defaults ?? Spec(),
       created = created ?? now();
  final String id, created;
  DateTime date;
  String place, notes;
  bool closed;
  Spec defaults;
  String get title => place.trim().isEmpty ? 'Vrije beurt' : place.trim();
  Json json() => {
    'id': id,
    'date': dayKey(date),
    'place': place,
    'notes': notes,
    'closed': closed,
    'defaults': defaults.json(),
    'created': created,
  };
  factory Visit.read(Json j) => Visit(
    id: j['id'],
    date: DateTime.parse(j['date']),
    place: j['place'],
    notes: j['notes'],
    closed: j['closed'],
    created: j['created'],
    defaults: Spec.read(object(j['defaults'])),
  );
}

class Photo {
  const Photo(
    this.hash,
    this.bytes,
    this.width,
    this.height,
    this.orientation,
    this.added, {
    this.captured,
  });
  final String hash, added;
  final String? captured;
  final int bytes, width, height, orientation;
  Json json() => {
    'hash': hash,
    'size': bytes,
    'width': width,
    'height': height,
    'orientation': orientation,
    'added': added,
    'captured': captured,
  };
  factory Photo.read(Json j) => Photo(
    j['hash'],
    j['size'],
    j['width'],
    j['height'],
    j['orientation'],
    j['added'],
    captured: j['captured'],
  );
}

enum Choice { proposed, checked, pending, excluded }

enum PhotoState {
  absent('Geen foto'),
  waiting('Te controleren'),
  preliminary('Voorlopig'),
  uncertain('Onbeslist'),
  checked('Nagekeken'),
  blocked('Niet scorebaar'),
  attachment('Bijlage');

  const PhotoState(this.label);
  final String label;
}

class Mark {
  Mark({
    String? id,
    this.x = 0,
    this.y = 0,
    this.count = 1,
    this.miss = false,
    this.bull,
    this.source = 'handmatig',
    this.choice = Choice.checked,
    this.reason = '',
    this.sourceX,
    this.sourceY,
    this.uncertaintyMm,
  }) : id = id ?? newId();
  final String id, source;
  double x, y;
  double? sourceX, sourceY;
  double? uncertaintyMm;
  String? bull;
  String reason;
  Choice choice;
  int count;
  bool miss;
  bool get accepted => choice == Choice.proposed || choice == Choice.checked;
  ShotImpact get impact => ShotImpact(
    id: id,
    xMm: x,
    yMm: y,
    multiplicity: count,
    targetBullId: bull,
    isMiss: miss,
    positionalUncertaintyMm: uncertaintyMm,
  );
  Json json() => {
    'id': id,
    'source': source,
    'x': x,
    'y': y,
    'u': sourceX,
    'v': sourceY,
    if (uncertaintyMm != null) 'uncertaintyMm': uncertaintyMm,
    'count': count,
    'miss': miss,
    'bull': bull,
    'choice': choice.name,
    'reason': reason,
  };
  factory Mark.read(Json j) => Mark(
    id: j['id'],
    source: j['source'],
    x: (j['x'] as num).toDouble(),
    y: (j['y'] as num).toDouble(),
    sourceX: (j['u'] as num?)?.toDouble(),
    sourceY: (j['v'] as num?)?.toDouble(),
    uncertaintyMm: (j['uncertaintyMm'] as num?)?.toDouble(),
    count: j['count'],
    miss: j['miss'],
    bull: j['bull'],
    reason: j['reason'],
    choice: Choice.values.byName(j['choice']),
  );
}

class Outcome {
  const Outcome(this.total, this.maximum, this.count, this.x);
  final int total, maximum;
  final int? count, x;
  double get percent => 100 * total / maximum;
  void validate({bool br = false}) {
    if (maximum <= 0 ||
        maximum > 10000000 ||
        total < 0 ||
        total > maximum ||
        (br && maximum != 250)) {
      throw FormatException(
        br ? 'BR50 heeft een maximum van 250.' : 'Controleer score en maximum.',
      );
    }
    if (count != null && (count! < 1 || count! > 1000000)) {
      throw const FormatException('Controleer het aantal.');
    }
    if (x != null && (x! < 0 || x! > (count ?? 1000000) || br && x! > 25)) {
      throw const FormatException('Controleer het aantal X.');
    }
  }

  Json json() => {'score': total, 'max': maximum, 'n': count, 'x': x};
  factory Outcome.read(Json j) => Outcome(j['score'], j['max'], j['n'], j['x']);
  @override
  String toString() => '$total/$maximum';
}

class Work {
  Work(
    this.spec, {
    this.photo,
    this.reference,
    this.anchor,
    this.trial,
    this.manual = false,
    this.turns = 0,
    this.status = PhotoState.absent,
    this.total = '',
    this.maximum = '',
    this.count = '',
    this.x = '',
    this.note = '',
    List<Mark>? marks,
    List<Json>? log,
  }) : marks = marks ?? [],
       log = log ?? [];
  Spec spec;
  int turns;
  String? photo, reference, trial;
  Json? anchor;
  PhotoState status;
  List<Mark> marks;
  List<Json> log;
  bool manual;
  String total, maximum, count, x, note;
  bool get aligned {
    if (photo == null) return anchor == null;
    final a = anchor, t = spec.rule.target;
    if (a == null ||
        t == null ||
        a['hash'] != photo ||
        (a['turns'] ?? 0) != turns ||
        a['rule'] != spec.rule.version) {
      return false;
    }
    final m = a['matrix'], corners = a['corners'];
    if (m is! List ||
        m.length != 9 ||
        !m.every((x) => x is num && x.isFinite) ||
        corners is! List ||
        corners.length != 4) {
      return false;
    }
    double area = 0;
    final vertices = <(double, double)>[];
    for (final (i, p) in corners.indexed) {
      if (p is! Map || p['x'] is! num || p['y'] is! num) return false;
      final x = (p['x'] as num).toDouble(), y = (p['y'] as num).toDouble();
      if (!x.isFinite || !y.isFinite || x < 0 || x > 1 || y < 0 || y > 1) return false;
      vertices.add((x, y));
      final num d = m[6] * x + m[7] * y + m[8];
      if (!d.isFinite || d.abs() < 1e-10) return false;
      final num u = (m[0] * x + m[1] * y + m[2]) / d, v = (m[3] * x + m[4] * y + m[5]) / d;
      final xx = t.physicalCardWidthMm * (i == 0 || i == 3 ? -.5 : .5);
      final yy = t.physicalCardHeightMm * (i < 2 ? -.5 : .5);
      if (!u.isFinite || !v.isFinite || (u - xx).abs() > .02 || (v - yy).abs() > .02) return false;
    }
    for (var i = 0; i < 4; i++) {
      final p = vertices[i], q = vertices[(i + 1) % 4], r = vertices[(i + 2) % 4];
      if ((q.$1 - p.$1) * (r.$2 - q.$2) - (q.$2 - p.$2) * (r.$1 - q.$1) <= 0) return false;
      area += p.$1 * q.$2 - q.$1 * p.$2;
    }
    return area > .02;
  }

  List<Mark> get pending => marks.where((m) => m.choice == Choice.pending).toList();
  List<Mark> get accepted => marks.where((m) => m.accepted).toList();
  Set<String> get emptyBulls => {
    for (final bull in spec.rule.target?.recordBulls ?? <TargetBull>[])
      if (!marks.any((m) => m.accepted && m.bull == bull.id)) bull.id,
  };
  bool get unresolved => status == PhotoState.uncertain || pending.isNotEmpty;
  void record(String type, [Mark? mark]) {
    log.add({'at': now(), 'action': type, 'trial': trial, if (mark != null) 'mark': mark.json()});
  }

  void setPhoto(String hash) {
    if (photo == hash) return;
    photo = hash;
    turns = 0;
    resetPositions();
    if (reference == hash) reference = null;
  }

  void rotate(int steps) {
    if (photo == null || steps % 4 == 0) return;
    turns = (turns + steps) % 4;
    resetPositions();
    record('gedraaid · ${turns * 90}°');
  }

  void resetPositions() {
    marks = [];
    anchor = null;
    trial = null;
    status = photo == null ? PhotoState.absent : PhotoState.waiting;
    record('nieuwe basis');
  }

  void refresh() {
    if (photo == null) {
      status = PhotoState.absent;
      return;
    }
    status = pending.isNotEmpty ? PhotoState.uncertain : PhotoState.preliminary;
  }

  Work copy() => Work.read(cloneJson(json()));
  Json json() => {
    'spec': spec.json(),
    'photo': photo,
    'reference': reference,
    'anchor': anchor,
    'trial': trial,
    'turns': turns,
    'status': status.name,
    'marks': marks.map((m) => m.json()).toList(),
    'manual': manual,
    'total': total,
    'max': maximum,
    'count': count,
    'x': x,
    'note': note,
    'log': log,
  };
  factory Work.read(Json j) => Work(
    Spec.read(object(j['spec'])),
    photo: j['photo'],
    reference: j['reference'],
    anchor: j['anchor'] == null ? null : object(j['anchor']),
    trial: j['trial'],
    manual: j['manual'],
    turns: j['turns'] ?? 0,
    status: PhotoState.values.byName(j['status']),
    marks: rows(j['marks'], Mark.read),
    total: j['total'],
    maximum: j['max'],
    count: j['count'],
    x: j['x'],
    note: j['note'],
    log: rows(j['log'], object),
  );
}

class Attempt {
  Attempt({
    required this.id,
    required this.at,
    required this.photo,
    required this.spec,
    required this.elapsed,
    required this.engine,
    required this.issues,
    required this.marks,
    this.anchor,
    this.proposal,
    this.failure,
    this.evidence = const {},
    this.previous,
  });
  final String id, at, photo, engine;
  final Spec spec;
  final int elapsed;
  final List<String> issues;
  final List<Mark> marks;
  final Json? anchor, previous;
  final Json evidence;
  final Outcome? proposal;
  final String? failure;
  Json json() => {
    'id': id,
    'at': at,
    'photo': photo,
    'spec': spec.json(),
    'elapsed': elapsed,
    'engine': engine,
    'issues': issues,
    'marks': marks.map((m) => m.json()).toList(),
    'anchor': anchor,
    'evidence': evidence,
    'outcome': proposal?.json(),
    'failure': failure,
    'previous': previous,
  };
  factory Attempt.read(Json j) => Attempt(
    id: j['id'],
    at: j['at'],
    photo: j['photo'],
    spec: Spec.read(object(j['spec'])),
    elapsed: j['elapsed'],
    engine: j['engine'],
    issues: List<String>.from(j['issues']),
    marks: rows(j['marks'], Mark.read),
    anchor: j['anchor'] == null ? null : object(j['anchor']),
    proposal: j['outcome'] == null ? null : Outcome.read(object(j['outcome'])),
    failure: j['failure'],
    evidence: object(j['evidence']),
    previous: j['previous'] == null ? null : object(j['previous']),
  );
}

class Revision {
  Revision(this.id, this.at, this.work, this.outcome);
  final String id, at;
  final Work work;
  final Outcome outcome;
  String get method => work.manual
      ? 'Handmatig'
      : work.trial != null
      ? 'Fotocontrole'
      : 'Aangeduid';
  String? get cohort {
    if (work.spec.cohort == null) return null;
    final unit = work.spec.rule.isBr
        ? 'vast 250'
        : outcome.count != null
        ? (outcome.maximum / outcome.count!).toStringAsFixed(6)
        : work.spec.measurable
        ? '10.000000'
        : null;
    return unit == null ? null : jsonEncode([work.spec.cohort, unit]);
  }

  Json json() => {'id': id, 'at': at, 'work': work.json(), 'outcome': outcome.json()};
  factory Revision.read(Json j) =>
      Revision(j['id'], j['at'], Work.read(object(j['work'])), Outcome.read(object(j['outcome'])));
}

class Sheet {
  Sheet(
    this.visit,
    this.work, {
    String? id,
    String? created,
    List<String>? photos,
    List<Revision>? revisions,
    List<Attempt>? attempts,
    this.dirty = true,
    this.generation = 0,
    this.job,
    this.deferred = false,
    this.paper,
    this.inspecting = false,
    this.filed = false,
    List<Json>? olderChecks,
  }) : id = id ?? newId(),
       created = created ?? now(),
       photos = photos ?? [],
       revisions = revisions ?? [],
       attempts = attempts ?? [],
       olderChecks = olderChecks ?? [];
  final String id, visit, created;
  final List<String> photos;
  final List<Revision> revisions;
  final List<Attempt> attempts;
  Work work;
  bool dirty, deferred;
  int generation;
  String? job;
  Json? paper;
  final List<Json> olderChecks;
  bool inspecting, filed;
  Iterable<Json> get printChecks sync* {
    yield* olderChecks;
    if (paper != null) yield paper!;
  }

  Json? get paperInfo => printChecks
      .where((p) => p['photo'] == work.photo && (p['turns'] ?? 0) == work.turns)
      .lastOrNull;
  void storeCheck(Json data) {
    if (paper != null) olderChecks.add(paper!);
    paper = data;
  }

  bool get untouchedPhoto =>
      active == null &&
      job == null &&
      work.photo != null &&
      work.anchor == null &&
      work.marks.isEmpty &&
      attempts.isEmpty &&
      work.note.isEmpty &&
      !work.manual &&
      work.status == PhotoState.waiting &&
      work.total.isEmpty &&
      work.count.isEmpty &&
      work.maximum.isEmpty &&
      work.x.isEmpty;
  // An archive action only changes the queue. An unresolved assessment,
  // edited result or failed analysis always needs individual attention.
  bool get canFileTogether =>
      !filed && !inspecting && untouchedPhoto && work.trial == null && work.reference == null;
  bool get canReopenTogether =>
      filed && !inspecting && job == null && active == null && work.photo != null;
  Revision? get active => revisions.lastOrNull;
  bool get open =>
      !filed &&
      (dirty ||
          active == null ||
          work.unresolved ||
          work.status == PhotoState.waiting ||
          work.status == PhotoState.preliminary);
  String get label => job != null
      ? 'Verwerken'
      : inspecting
      ? 'Fotocontrole'
      : filed
      ? 'Alleen foto'
      : work.unresolved
      ? 'Onbeslist'
      : work.status == PhotoState.blocked
      ? 'Niet scorebaar'
      : dirty && active != null
      ? 'Wijziging'
      : active != null && !open
      ? 'Bevestigd'
      : work.photo == null
      ? 'Concept'
      : work.status.label;
  void touch() {
    dirty = true;
    generation++;
    job = null;
    deferred = false;
    filed = false;
  }

  void discard() {
    if (active == null) return;
    work = active!.work.copy();
    dirty = false;
    job = null;
    generation++;
    deferred = false;
  }

  Json json() => {
    'id': id,
    'visit': visit,
    'created': created,
    'work': work.json(),
    'photos': photos,
    'revisions': revisions.map((r) => r.json()).toList(),
    'attempts': attempts.map((t) => t.json()).toList(),
    'dirty': dirty,
    'generation': generation,
    'job': job,
    'deferred': deferred,
    'paper': paper,
    'inspecting': inspecting,
    'olderChecks': olderChecks,
    'filed': filed,
  };
  factory Sheet.read(Json j) => Sheet(
    j['visit'],
    Work.read(object(j['work'])),
    id: j['id'],
    created: j['created'],
    photos: List<String>.from(j['photos']),
    revisions: rows(j['revisions'], Revision.read),
    attempts: rows(j['attempts'], Attempt.read),
    dirty: j['dirty'],
    generation: j['generation'],
    job: j['job'],
    deferred: j['deferred'],
    paper: j['paper'] == null ? null : object(j['paper']),
    inspecting: j['inspecting'] ?? false,
    olderChecks: rows(j['olderChecks'], object),
    filed: j['filed'] ?? false,
  );
}
