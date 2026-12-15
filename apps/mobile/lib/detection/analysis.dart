import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:shooting_companion_domain/domain.dart';
import 'package:shooting_companion_vision_api/vision_api.dart';
import 'package:shooting_companion_vision_ffi/vision_ffi.dart';
import 'package:shooting_companion_photo_geometry/photo_geometry.dart' as g;

import '../domain/models.dart';
import '../domain/scoring.dart';
import '../data/logbook.dart';
import '../media/photos.dart';
import 'paper.dart';

String issueName(VisionQualityIssueCode code) => switch (code) {
  VisionQualityIssueCode.blurred => 'Onscherpte',
  VisionQualityIssueCode.resolutionTooLow => 'Te weinig detail',
  VisionQualityIssueCode.lowContrast => 'Laag contrast',
  VisionQualityIssueCode.overexposed => 'Overbelichting',
  VisionQualityIssueCode.underexposed => 'Donkere zones',
  VisionQualityIssueCode.extremePerspective => 'Perspectief',
  VisionQualityIssueCode.clippedTarget => 'Afgesneden rand',
  _ => 'Onleesbare foto',
};

List<String> validatePhoto(AnalyzeTargetResult r) {
  final issues = {for (final i in r.qualityAssessment.issues) issueName(i.code)};
  if (r.diagnosticMetrics['local_glare'] == 1) issues.add('Mogelijke reflectie');
  if (r.diagnosticMetrics['check_edges'] == 1) issues.add('Controleer papierranden');
  if ((r.diagnosticMetrics['ring_support'] ?? 1) < .6) issues.add('Controleer kaarttype en schaal');
  if (r.registrationResult.status != VisionRegistrationStatus.registered) {
    issues.add('Uitlijning mislukt');
  }
  if (r.candidateImpacts.any((m) => m.detectorEvidence?.possibleOverlap == true)) {
    issues.add('Mogelijke overlap');
  }
  if (r.status == VisionAnalysisStatus.completed && r.candidateImpacts.isEmpty) {
    issues.add('Geen voorstellen');
  }
  return issues.toList();
}

Json manualAlignment(Work work, List<g.NormalizedPoint> points) {
  final t = work.spec.rule.target!;
  final result = g.ManualPhotoAlignment.build(
    corners: g.NormalizedQuad.fromOrderedPoints(points),
    cardWidthMm: t.physicalCardWidthMm,
    cardHeightMm: t.physicalCardHeightMm,
  );
  if (!result.isValid) {
    throw const FormatException('De hoeken vormen geen geldige kaart. Probeer opnieuw.');
  }
  return {
    'corners': points.map((p) => p.toJson()).toList(),
    'matrix': result.alignment!.homographyMatrix,
    'hash': work.photo,
    'turns': work.turns,
    'rule': work.spec.rule.version,
    'method': 'handmatig',
  };
}

void alignWork(Work work, Json anchor) {
  final matrix = g.ProjectiveTransform(List<double>.from(anchor['matrix']));
  final old = work.anchor == null
      ? null
      : g.ProjectiveTransform(List<double>.from(work.anchor!['matrix'])).inverse();
  for (final m in work.marks.where((m) => !m.miss)) {
    final src = m.sourceX != null && m.sourceY != null
        ? g.TransformPoint(m.sourceX!, m.sourceY!)
        : old?.apply(g.TransformPoint(m.x, m.y));
    if (src == null) throw const FormatException('Deze markering heeft geen fotopositie.');
    final q = matrix.apply(src);
    m.x = q.x;
    m.y = q.y;
    m.bull = work.spec.rule.target!.bullAt(m.x, m.y)?.id;
    if (m.choice != Choice.excluded) {
      m.choice = Choice.pending;
      m.reason = 'Opnieuw uitgelijnd';
    }
  }
  work.anchor = anchor;
  work.record('uitlijning aanpassen');
  work.refresh();
}

abstract interface class Analyzer {
  Future<Attempt> analyzePhoto(String id, Work w, File image);
}

class LocalAnalyzer implements Analyzer {
  LocalAnalyzer({VisionAnalyzer? engine}) : engine = engine ?? VisionFfiAnalyzer();
  final VisionAnalyzer engine;
  @override
  Future<Attempt> analyzePhoto(String id, Work w, File image) async {
    if (!w.spec.measurable || w.photo == null) {
      throw const FormatException('Geen ondersteund profiel of foto.');
    }
    final watch = Stopwatch()..start();
    final t = w.spec.rule.target!;
    final a = w.anchor;
    final r = await engine.analyze(
      AnalyzeTargetRequest(
        jobId: id,
        imagePath: image.path,
        targetProfileSnapshot: t,
        projectileDiameterMm: w.spec.rule.gauge!,
        processingOptions: const VisionProcessingOptions(minimumLongSidePx: 1200),
        optionalManualAlignment: a != null && a['method'] == 'handmatig' && w.aligned
            ? VisionManualAlignment(
                orderedSourceCornersNormalized: rows(a['corners'], VisionPoint.fromJson),
                sourceNormalizedToCardMmHomography: List<double>.from(a['matrix']),
              )
            : null,
      ),
    );
    final issues = validatePhoto(r);
    final reg = r.registrationResult;
    final success =
        reg.status == VisionRegistrationStatus.registered &&
        reg.orderedSourceCornersNormalized.length == 4 &&
        r.status == VisionAnalysisStatus.completed &&
        reg.sourceNormalizedToCardMmHomography != null &&
        r.qualityAssessment.status != VisionQualityStatus.rejected;
    final Json? anchor = success
        ? {
            'method': a?['method'] == 'handmatig' ? 'handmatig' : 'automatisch',
            'hash': w.photo,
            'turns': w.turns,
            'rule': w.spec.rule.version,
            'matrix': reg.sourceNormalizedToCardMmHomography,
            'corners': reg.orderedSourceCornersNormalized.map((p) => p.toJson()).toList(),
          }
        : null;
    final marks = <Mark>[];
    if (success) {
      for (final p in r.candidateImpacts) {
        final bull = t.bullAt(p.cardXMm, p.cardYMm);
        final sight = bull?.role == TargetBullRole.sighter;
        final edge =
            w.spec.rule.isBr &&
            (bull == null ||
                math.min(
                      bull.scoringWidthMm / 2 - (bull.centerXMm - p.cardXMm).abs(),
                      bull.scoringHeightMm / 2 - (bull.centerYMm - p.cardYMm).abs(),
                    ) <
                    w.spec.rule.gauge! / 2);
        final reason = sight
            ? 'Proefroos'
            : edge
            ? 'Vakgrens'
            : p.detectorEvidence?.possibleOverlap == true
            ? 'Mogelijke overlap'
            : p.confidenceBand != VisionConfidenceBand.high
            ? 'Controleer markering'
            : '';
        marks.add(
          Mark(
            id: p.id,
            x: p.cardXMm,
            y: p.cardYMm,
            sourceX: p.sourceImageXNormalized,
            sourceY: p.sourceImageYNormalized,
            // Proximity to printed ink is kept in the raw evidence. Only
            // the scoring rules know whether the value or X can change.
            uncertaintyMm: math.max(.75, p.boundaryUncertaintyMm + t.lineThicknessMm / 2),
            bull: bull?.id,
            source: 'OpenCV',
            reason: reason,
            choice: sight
                ? Choice.excluded
                : reason.isEmpty
                ? Choice.proposed
                : Choice.pending,
          ),
        );
      }
    }
    final preview = Work(
      w.spec.copy(),
      photo: w.photo,
      anchor: anchor,
      marks: marks,
      turns: w.turns,
    );
    for (final id in boundaries(preview)) {
      final m = marks.firstWhere((m) => m.id == id);
      m.choice = Choice.pending;
      m.reason = 'Scoregrens';
    }
    preview.refresh();
    final previous = w.marks.isNotEmpty || w.anchor != null ? w.json() : null;
    return Attempt(
      id: id,
      at: now(),
      photo: w.photo!,
      spec: w.spec.copy(),
      elapsed: watch.elapsedMilliseconds,
      engine: 'OpenCV 4.14 · ${r.engineVersion} · controle 2',
      issues: issues,
      marks: marks,
      anchor: anchor,
      proposal: success ? calculateScore(preview) : null,
      evidence: {...object(r.toJson()), 'turns': w.turns},
      previous: previous,
      failure: success
          ? null
          : issues.contains('Te weinig detail')
          ? 'De foto heeft te weinig detail.'
          : 'Geen betrouwbare uitlijning. Controleer het kaarttype of kies de vier hoeken.',
    );
  }
}

/// One serial worker per open logbook. The job token survives process death.
/// The saved generation and object identity prevent an obsolete completion
/// from replacing user edits or a restored card.
class ProcessingQueue {
  ProcessingQueue(this.book, {Analyzer? analyzer, this.probe = inspectPaper})
    : engine = analyzer ?? LocalAnalyzer();
  final Future<Json> Function(String) probe;
  static final _instances = Expando<ProcessingQueue>();
  static ProcessingQueue of(Logbook book) => _instances[book] ??= ProcessingQueue(book);
  final Logbook book;
  final Analyzer engine;
  final _checking = <Sheet>{};
  Future<void> _tail = Future.value();
  Future<void> get idle async {
    // Print-only checks can append scoring work while the queue drains.
    while (true) {
      final pending = _tail;
      await pending;
      if (identical(_tail, pending)) return;
    }
  }

  Future<void> intake(Sheet c) async {
    final hash = c.work.photo;
    if (hash == null || _checking.contains(c) || c.job != null) return;
    if (!c.inspecting) {
      c.inspecting = true;
      await book.save(c, edited: false);
    }
    _inspect(c);
  }

  void _inspect(Sheet c) {
    if (!_checking.add(c)) return;
    final hash = c.work.photo;
    final turns = c.work.turns;
    final generation = c.generation;
    final id = c.id;
    _tail = _tail
        .then((_) async {
          if (!identical(book.data.cards[id], c)) return;
          Json data;
          try {
            data = await PhotoStore(book).checkPrint(hash!, turns, probe);
          } catch (_) {
            data = {
              'profile': '',
              'flags': ['failed'],
              'version': 1,
            };
          }
          if (!identical(book.data.cards[id], c)) return;
          final changed = c.work.photo != null && (c.work.photo != hash || c.work.turns != turns);
          c.inspecting = changed;
          if (hash != null && c.photos.contains(hash)) {
            c.storeCheck({...data, 'photo': hash, 'turns': turns, 'at': now()});
          }
          await book.save(c, edited: false);
          if (changed) return;
          final suggested = suggestion(c);
          if (c.generation == generation &&
              c.untouchedPhoto &&
              !c.filed &&
              !(data['flags'] as List? ?? const []).any((f) => f == 'failed' || f == 'turn') &&
              (suggested == null || suggested == c.work.spec.rule)) {
            await schedule(c);
          }
        })
        .catchError((Object error, StackTrace stack) {
          c.inspecting = false;
          book.publish();
        })
        .whenComplete(() {
          _checking.remove(c);
          if (c.inspecting && identical(book.data.cards[id], c)) _inspect(c);
        });
  }

  Future<void> schedule(Sheet c) async {
    if (!book.experimental ||
        !c.work.spec.measurable ||
        c.work.photo == null ||
        c.job != null ||
        c.inspecting ||
        c.filed) {
      return;
    }
    c.job = newId();
    await book.save(c, edited: false);
    _enqueue(c);
  }

  Future<void> resume() async {
    for (final c in book.cards.toList()) {
      if (c.inspecting && c.job == null) {
        _inspect(c);
        continue;
      }
      if (c.job == null) continue;
      if (book.experimental && c.work.spec.measurable && c.work.photo != null) {
        _enqueue(c);
      } else {
        c.job = null;
        await book.save(c, edited: false);
      }
    }
  }

  void inspectImported(List<Sheet> selection) {
    for (final c in selection) {
      if (c.inspecting && c.work.photo != null) _inspect(c);
    }
  }

  void _enqueue(Sheet c) {
    final id = c.job!;
    final version = c.generation;
    bool current() => book.data.cards[c.id] == c && c.job == id && c.generation == version;
    _tail = _tail
        .then((_) async {
          if (!current()) return;
          if (!book.experimental) {
            c.job = null;
            await book.save(c, edited: false);
            return;
          }
          final work = c.work.copy();
          final timer = Stopwatch()..start();
          late Attempt result;
          try {
            final image = await PhotoStore(book).prepare(work.photo!, turns: work.turns);
            result = await engine.analyzePhoto(id, work, image);
          } catch (e) {
            result = Attempt(
              id: id,
              at: now(),
              photo: work.photo!,
              spec: work.spec.copy(),
              elapsed: timer.elapsedMilliseconds,
              engine: 'Lokale fotocontrole',
              issues: [e is FormatException ? 'Onleesbare foto' : 'Analyse mislukt'],
              failure: e is FormatException
                  ? e.message
                  : 'De fotocontrole is mislukt. Je kunt handmatig verder.',
              marks: [],
              previous: work.json(),
            );
          }
          if (book.data.cards[c.id] != c) return;
          c.attempts.add(result);
          if (current()) {
            c.job = null;
            if (book.experimental && result.failure == null) {
              c.work
                ..anchor = result.anchor
                ..trial = result.id
                ..manual = false
                ..marks = result.marks.map((m) => Mark.read(m.json())).toList();
              c.work.record('voorstel ontvangen');
              c.work.refresh();
              c.touch();
            } else if (result.failure != null && c.work.anchor == null && c.work.marks.isEmpty) {
              c.work.status = PhotoState.blocked;
            }
          }
          await book.save(c, edited: false);
        })
        .catchError((Object error, StackTrace stack) async {
          if (current()) {
            c.job = null;
            c.work.status = PhotoState.blocked;
            await book.save(c, edited: false);
          }
        });
  }
}
