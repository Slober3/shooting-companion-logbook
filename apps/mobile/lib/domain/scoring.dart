import 'dart:math' as math;

import 'package:shooting_companion_photo_geometry/photo_geometry.dart';
import 'package:shooting_companion_scoring/scoring.dart';

import 'models.dart';

export 'package:shooting_companion_scoring/scoring.dart' show ScoredImpact;

Outcome manualResult(Work w) {
  if (w.perPoint) {
    return w.pointResult ??
        (throw const FormatException('Vul de punten aan. BR50 vraagt één waarde per vak.'));
  }
  int? read(String field, {bool required = false}) {
    if (field.trim().isEmpty && !required) return null;
    final value = int.tryParse(field.trim(), radix: 10);
    if (value == null) {
      throw const FormatException('Vul een score in. Gebruik alleen gehele getallen.');
    }
    return value;
  }

  final score = Outcome(
    read(w.total, required: true)!,
    w.spec.rule.isBr ? 250 : read(w.maximum) ?? w.inferredMaximum,
    read(w.count),
    read(w.x),
  );
  score.validate(br: w.spec.rule.isBr, allowUnknownMaximum: w.allowsUnknownMaximum);
  return score;
}

ScoreResult? details(Work w) {
  if (!w.spec.measurable || !w.aligned || w.status == PhotoState.blocked || w.accepted.isEmpty) {
    return null;
  }
  final target = w.spec.scoringTarget!;
  final crop = w.partial ? ProjectiveTransform(List<double>.from(w.anchor!['matrix'])) : null;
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
    if (crop != null && !m.miss) {
      final x = m.sourceX, y = m.sourceY;
      if (x == null ||
          y == null ||
          !x.isFinite ||
          !y.isFinite ||
          x < 0 ||
          y < 0 ||
          x > 1 ||
          y > 1 ||
          crop.apply(TransformPoint(x, y)).distanceTo(TransformPoint(m.x, m.y)) > .02) {
        return null;
      }
    }
  }
  return ScoreEngine.score(
    target: target,
    impacts: w.accepted.map((m) {
      if (!w.partial || m.miss) return m.impact;
      // The uncertainty from the observed ring grows away from the centre.
      final relative = (w.anchor!['relativeError'] as num).toDouble();
      return m.impact.copyWith(
        positionalUncertaintyMm: math.max(
          m.uncertaintyMm ?? 0,
          1 + math.sqrt(m.x * m.x + m.y * m.y) * relative,
        ),
      );
    }),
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
  final n = w.manual
      ? w.perPoint
            ? w.entries.length
            : int.tryParse(w.count)
      : w.accepted.fold<int>(0, (sum, m) => sum + m.count);
  if (w.spec.count == null || n == null || n == w.spec.count) return null;
  return '$n geregistreerd · ${w.spec.count} verwacht. Het verschil blijft open.';
}
