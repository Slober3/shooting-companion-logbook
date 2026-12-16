import 'dart:convert';

import '../domain/models.dart';
import '../detection/paper.dart';

enum Facet {
  place('Locatie'),
  discipline('Discipline'),
  card('Kaarttype'),
  distance('Afstand'),
  measure('Scoreprofiel'),
  method('Methode'),
  status('Controlestatus'),
  rules('Regeleditie'),
  print('Vermoedelijk kaarttype');

  const Facet(this.title);
  final String title;
}

class Entry {
  Entry(this.visit, this.card, this.number);
  final Visit visit;
  final Sheet card;
  final int number;
  Revision? get active => card.active;
  // A later draft may change the profile. The confirmed result continues to
  // belong to its own profile, with the current visit date.
  Work get result => active?.work ?? card.work;
  Spec get spec => result.spec;
  String? get comparisonNote {
    final r = active;
    if (r == null) return 'Posities zonder score';
    if (r.cohort != null) return null;
    if (r.outcome.maximum == null) return 'Geen percentage zonder maximum';
    if (!result.manual && result.partial) return 'Deelfoto · buiten het verloop';
    if (spec.measure == Spec.mixed) return 'Gemengd · buiten het verloop';
    final missing = [
      if (!spec.rule.known) 'kaarttype',
      if (spec.meters == null) 'afstand',
      if (spec.rule.known && !spec.measurable && r.outcome.count == null) 'aantal',
    ];
    return missing.isEmpty ? 'Aparte telregel' : 'Voor verloop nog ${missing.join(' en ')} nodig';
  }

  String get title => 'Kaart $number · ${spec.title}';
  String value(Facet f) => switch (f) {
    Facet.place => visit.place.trim(),
    Facet.discipline => spec.discipline.trim(),
    Facet.card => spec.rule.name,
    Facet.distance => spec.meters == null ? '' : '${formatNumber(spec.meters!)} m',
    Facet.measure => spec.measure.trim(),
    Facet.method => active?.method ?? 'Concept',
    Facet.status => card.label,
    Facet.rules => spec.rule.edition,
    Facet.print => suggestion(card)?.name ?? '',
  };
}

class Filter {
  String query = '';
  DateTime? from, until;
  final values = <Facet, String>{};
  bool open = false;
  bool get empty => query.isEmpty && from == null && until == null && values.isEmpty && !open;
  bool get dates => from != null || until != null;
  void clear() {
    query = '';
    from = null;
    until = null;
    values.clear();
    open = false;
  }

  bool validDate(Visit v) =>
      (from == null || !v.date.isBefore(from!)) && (until == null || !v.date.isAfter(until!));
  bool matches(Entry e) {
    if (open && !e.card.open || !validDate(e.visit)) return false;
    for (final item in values.entries) {
      if (item.value != e.value(item.key)) return false;
    }
    if (query.trim().isEmpty) return true;
    final text = [
      e.visit.place,
      e.visit.notes,
      dayKey(e.visit.date),
      e.card.work.note,
      e.result.note,
      e.title,
      e.card.work.spec.title,
      e.spec.discipline,
      e.spec.measure,
      e.active?.method ?? '',
      e.active?.outcome.toString() ?? '',
      suggestion(e.card)?.name ?? '',
      ...photoWarnings(e.card),
    ].join(' ').toLowerCase();
    return query.toLowerCase().trim().split(RegExp(r'\s+')).every(text.contains);
  }

  bool matchesEmpty(Visit visit) =>
      !open &&
      validDate(visit) &&
      values.keys.every((k) => k == Facet.place) &&
      (!values.containsKey(Facet.place) || values[Facet.place] == visit.place.trim()) &&
      '${visit.place} ${visit.notes} ${dayKey(visit.date)}'.toLowerCase().contains(
        query.toLowerCase().trim(),
      );
}

class History {
  History(Iterable<Visit> ordered, Iterable<Sheet> cards, Filter filter) {
    final byVisit = <String, List<Sheet>>{};
    for (final c in cards) {
      (byVisit[c.visit] ??= []).add(c);
    }
    for (final v in ordered) {
      final group = byVisit[v.id] ?? const <Sheet>[];
      final matched = <Sheet>[];
      for (final (i, c) in group.indexed) {
        final e = Entry(v, c, i + 1);
        for (final key in Facet.values) {
          options[key]!.add(e.value(key));
        }
        if (!filter.matches(e)) continue;
        matched.add(c);
        entries.add(e);
        if (c.active != null) confirmed.add(e);
      }
      if (matched.isNotEmpty || group.isEmpty && filter.matchesEmpty(v)) {
        visits.add((v, matched));
        options[Facet.place]!.add(v.place.trim());
      }
    }
  }
  final visits = <(Visit, List<Sheet>)>[];
  final options = {for (final f in Facet.values) f: <String>{}};
  final entries = <Entry>[], confirmed = <Entry>[];

  // Visits are already ordered newest first, cards within a visit oldest first.
  List<Entry> get results {
    final visible = <Entry>[];
    var start = 0;
    while (start < entries.length) {
      var end = start + 1;
      while (end < entries.length && entries[end].visit == entries[start].visit) {
        end++;
      }
      for (int i = end - 1; i >= start; i--) {
        final e = entries[i];
        if (e.active != null || e.card.filed && e.result.marks.isNotEmpty) visible.add(e);
      }
      start = end;
    }
    return visible;
  }
}

class Trend {
  final entries = <Entry>[];
  int total = 0, maximum = 0;
  void add(Entry e) {
    final result = e.active!.outcome;
    entries.add(e);
    total += result.total;
    maximum += result.maximum!;
  }

  int get visits => entries.map((e) => e.visit.id).toSet().length;
  List<Trend> get byVisit {
    final map = <String, Trend>{};
    for (final e in entries) {
      (map[e.visit.id] ??= Trend()).add(e);
    }
    return map.values.toList();
  }

  // This is a descriptive difference. Scores from incompatible groups can
  // never be compared just because their percentages share a scale.
  double? differenceFrom(Trend earlier) {
    if (entries.isEmpty || earlier.entries.isEmpty) return null;
    final key = entries.first.active?.cohort;
    if (key == null || [...entries, ...earlier.entries].any((e) => e.active?.cohort != key)) {
      return null;
    }
    return percent - earlier.percent;
  }

  double get percent => 100 * total / maximum;
  String get title {
    final e = entries.first;
    final s = e.spec;
    final r = e.active!.outcome;
    return [
      s.title,
      if (e.active!.work.manual && s.measure.trim().isEmpty) 'Handmatig · standaard',
      if (!e.active!.work.manual && s.centreOnly) s.scoringLabel,
      if (s.measure.isNotEmpty) s.measure,
      if (s.discipline.trim().isNotEmpty) s.discipline.trim(),
      if (!s.rule.isBr && r.count != null && r.maximum! / r.count! != 10)
        '${formatNumber(r.maximum! / r.count!)} p. per stuk',
    ].join(' · ');
  }
}

/// Compare the first complete proposal to the first review derived from it.
/// A manual score, another photograph or a later correction cannot replace it.
class Comparison {
  Comparison(this.entry, this.trial, this.review);
  final Entry entry;
  final Attempt trial;
  final Revision review;
  int get delta => review.outcome.total - trial.proposal!.total;
  double get absolutePoints => (review.outcome.percent! - trial.proposal!.percent!).abs();
  int actions(String action) =>
      review.work.log.where((l) => l['trial'] == trial.id && l['action'] == action).length;
  int get added => actions('toegevoegd');
  int get removed => actions('verwijderd');
  int get moved => actions('verplaatst');
  static Comparison? first(Entry e) {
    final trial = e.card.attempts.where((t) => t.proposal != null && t.failure == null).firstOrNull;
    if (trial == null) return null;
    final review = e.card.revisions
        .where(
          (r) =>
              !r.work.manual &&
              r.work.trial == trial.id &&
              r.work.spec.rule.version == trial.spec.rule.version &&
              r.work.spec.measure == trial.spec.measure &&
              r.work.photo == trial.photo &&
              r.work.status == PhotoState.checked,
        )
        .firstOrNull;
    return review == null ? null : Comparison(e, trial, review);
  }
}

class Reports {
  final groups = <String, Trend>{};
  final pairs = <Comparison>[];
  final problems = <String, List<Entry>>{};
  int missing = 0, mixed = 0, unresolved = 0, attempted = 0, affected = 0;
  int get unchanged => pairs.where((pair) => pair.delta == 0).length;
  double? get average => pairs.isEmpty
      ? null
      : pairs.fold<double>(0, (sum, p) => sum + p.absolutePoints) / pairs.length;
  int get added => allReviews.fold(0, (n, p) => n + p.added);
  int get removed => allReviews.fold(0, (n, p) => n + p.removed);
  int get moved => allReviews.fold(0, (n, p) => n + p.moved);
  final differentMaximum = <Comparison>[];
  Iterable<Comparison> get allReviews => pairs.followedBy(differentMaximum);
}

Reports calculateReports(Iterable<Entry> selection) {
  final report = Reports();
  for (final e in selection) {
    if (e.active != null) {
      final key = e.active!.cohort;
      if (key != null) {
        (report.groups[key] ??= Trend()).add(e);
      } else {
        if (e.spec.measure == Spec.mixed) report.mixed++;
        report.missing++;
      }
    }
    if (e.card.work.unresolved) report.unresolved++;
    final first = e.card.attempts.firstOrNull;
    final print = e.card.printChecks.firstOrNull;
    if (first == null && print == null) continue;
    report.attempted++;
    final same =
        print == null ||
        first?.photo == print['photo'] && (first?.evidence['turns'] ?? 0) == (print['turns'] ?? 0);
    final issues = {...printFlags(print), if (same) ...first?.issues ?? const <String>[]};
    if (same && first?.failure != null && issues.isEmpty) issues.add('Analyse mislukt');
    if (same && first?.marks.any((m) => m.choice == Choice.pending) == true) {
      issues.add('Twijfel bij markeringen');
    }
    if (issues.isNotEmpty) report.affected++;
    for (final v in issues) {
      (report.problems[v] ??= []).add(e);
    }
    final pair = Comparison.first(e);
    if (pair != null) {
      if (pair.trial.proposal!.maximum == pair.review.outcome.maximum) {
        report.pairs.add(pair);
      } else {
        report.differentMaximum.add(pair);
      }
    }
  }
  for (final group in report.groups.values) {
    group.entries.sort((a, b) {
      final byDay = a.visit.date.compareTo(b.visit.date);
      return byDay != 0 ? byDay : a.card.created.compareTo(b.card.created);
    });
  }
  return report;
}

String csvCell(Object? value) {
  if (value == null) return '';
  if (value is num) return value.toString().replaceFirst('.', ',');
  var s = value.toString().replaceAll('\u0000', '');
  if (RegExp(r'^[\s\uFEFF\u0000-\u001f]*[=+\-@＝＋－＠]|^[\t\r\n]').hasMatch(s)) s = "'$s";
  return '"${s.replaceAll('"', '""')}"';
}

/// UTF-8 BOM, semicolon separator, decimal comma and CRLF for Dutch Excel.
String exportCsv(History history) {
  final exportedAt = DateTime.now();
  final out = StringBuffer('\ufeff');
  void row(List<Object?> values) => out.write('${values.map(csvCell).join(';')}\r\n');
  row([
    'Datum',
    'Locatie',
    'Discipline',
    'Beurt-ID',
    'Kaartnummer',
    'Kaart-ID',
    'Kaarttype',
    'Profielversie',
    'Regeleditie',
    'Scoreprofiel',
    'Afstand (m)',
    'Methode',
    'Score',
    'Maximum',
    'Percentage',
    'Aantal',
    'X-count',
    'Foto',
    'Beurtnotitie',
    'Kaartnotitie',
    'Versie-ID',
    'Bevestigd (UTC)',
    'Telregel',
    'Punten',
    'Deelfoto',
    'Start beurt (lokaal)',
    'Einde beurt (lokaal)',
    'Duur beurt (s)',
    'Pauzes beurt (s)',
    'Beurtstatus',
  ]);
  for (final e in history.confirmed) {
    final r = e.active!, s = e.spec, o = r.outcome;
    row([
      dayKey(e.visit.date),
      e.visit.place,
      s.discipline,
      e.visit.id,
      e.number,
      e.card.id,
      s.rule.name,
      s.rule.target?.versionedId ?? s.rule.key,
      s.rule.edition,
      s.measure,
      s.meters,
      r.method,
      o.total,
      o.maximum,
      o.percent == null ? null : double.parse(o.percent!.toStringAsFixed(4)),
      o.count,
      o.x,
      r.work.status.label,
      e.visit.notes,
      r.work.note,
      r.id,
      r.at,
      r.work.manual ? r.method : s.scoringLabel,
      r.work.manual && r.work.perPoint ? r.work.entries.join(' ') : '',
      !r.work.manual && r.work.partial ? 'Ja' : '',
      e.visit.startedAt?.toIso8601String(),
      e.visit.endedAt?.toIso8601String(),
      e.visit.durationAt(exportedAt)?.inSeconds,
      e.visit.startedAt == null ? null : e.visit.pauseDuration.inSeconds,
      e.visit.closed ? 'Afgesloten' : 'Open',
    ]);
  }
  return out.toString();
}

List<int> csvBytes(History selection) => utf8.encode(exportCsv(selection));
