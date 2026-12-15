import 'package:shooting_companion_scoring/scoring.dart';

import 'models.dart';

export 'package:shooting_companion_scoring/scoring.dart' show ScoredImpact;

Outcome manualResult(Work w) {
  int? read(String field, {bool required = false}) {
    if (field.trim().isEmpty && !required) return null;
    final value = int.tryParse(field.trim());
    if (value == null) {
      throw const FormatException('Vul de score en het maximum in met gehele getallen.');
    }
    return value;
  }

  final score = Outcome(
    read(w.total, required: true)!,
    w.spec.rule.isBr ? 250 : read(w.maximum, required: true)!,
    read(w.count),
    read(w.x),
  );
  score.validate(br: w.spec.rule.isBr);
  return score;
}

ScoreResult? details(Work w) {
  if (!w.spec.measurable || !w.aligned || w.status == PhotoState.blocked || w.accepted.isEmpty) {
    return null;
  }
  final target = w.spec.rule.target!;
  for (final m in w.accepted) {
    if (m.count < 1 ||
        m.count > 1000 ||
        !m.x.isFinite ||
        !m.y.isFinite ||
        m.x.abs() > target.physicalCardWidthMm / 2 ||
        m.y.abs() > target.physicalCardHeightMm / 2) {
      return null;
    }
    if (w.spec.rule.isBr &&
        (m.bull == null ||
            (m.miss
                ? !target.recordBulls.any((b) => b.id == m.bull)
                : target.bullAt(m.x, m.y, recordOnly: true)?.id != m.bull))) {
      return null;
    }
  }
  return ScoreEngine.score(
    target: target,
    impacts: w.accepted.map((m) => m.impact),
    projectileDiameterMm: w.spec.rule.gauge!,
  );
}

Outcome? calculateScore(Work w, {bool complete = true}) {
  final detail = details(w);
  if (detail == null) return null;
  if (complete && (w.unresolved || w.emptyBulls.isNotEmpty)) return null;
  return Outcome(
    detail.total,
    detail.maximumPossible,
    detail.actualShotCount,
    detail.innerTenCount,
  );
}

Set<String> boundaries(Work w) => {
  for (final shot in details(w)?.shots ?? <ScoredImpact>[])
    if (shot.isBoundaryUncertain &&
        w.marks.any((m) => m.id == shot.impact.id && m.choice != Choice.checked))
      shot.impact.id,
};

/// A proposed sum is never persisted as an approved result without this call.
Revision reviewed(Work source) {
  final work = source.copy();
  final Outcome result;
  if (work.manual) {
    result = manualResult(work);
    if (work.status == PhotoState.attachment &&
        (work.photo == null ||
            work.marks.isNotEmpty ||
            work.trial != null ||
            work.anchor != null)) {
      throw const FormatException('Een foto met een beoordeling kan geen losse bijlage zijn.');
    }
    if (work.photo != null &&
        (work.status == PhotoState.waiting || work.status == PhotoState.preliminary)) {
      work.status = PhotoState.uncertain;
    }
  } else {
    if (!work.spec.measurable) {
      throw const FormatException('Kies een ondersteund scoreprofiel of vul zelf een score in.');
    }
    if (!work.aligned || work.status == PhotoState.blocked) {
      throw const FormatException('Controleer eerst de uitlijning en schaal.');
    }
    if (work.unresolved || boundaries(work).isNotEmpty) {
      throw const FormatException('Beoordeel de open markeringen of bewaar de kaart voor later.');
    }
    if (work.emptyBulls.isNotEmpty) {
      throw const FormatException('Er zijn nog open wedstrijdvakken.');
    }
    final checked = calculateScore(work);
    if (checked == null) {
      throw const FormatException('Controleer de markeringen of registreer een misser.');
    }
    checked.validate(br: work.spec.rule.isBr);
    result = checked;
    for (final m in work.accepted) {
      m.choice = Choice.checked;
    }
    if (work.photo != null) work.status = PhotoState.checked;
  }
  work.record(work.manual ? 'handmatig bevestigd' : 'nagekeken');
  return Revision(newId(), now(), work, result);
}

String? expectedWarning(Work w) {
  final n = w.manual ? int.tryParse(w.count) : w.accepted.fold<int>(0, (sum, m) => sum + m.count);
  if (w.spec.count == null || n == null || n == w.spec.count) return null;
  return '$n geregistreerd · ${w.spec.count} verwacht. Het verschil blijft open.';
}
