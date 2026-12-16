import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shooting_companion_logbook/detection/analysis.dart';
import 'package:shooting_companion_logbook/detection/partial.dart';
import 'package:shooting_companion_logbook/domain/models.dart';
import 'package:shooting_companion_logbook/domain/scoring.dart';
import 'package:shooting_companion_photo_geometry/photo_geometry.dart';
import 'package:shooting_companion_vision_api/vision_api.dart';

const center = NormalizedPoint(.4, .5);
const points = [center, NormalizedPoint(.6, .5), NormalizedPoint(.4, .75)];

Json anchor({List<NormalizedPoint> inputs = points, Rule? rule, int ring = 7}) => circleAlignment(
  rule: rule ?? Rule.precision,
  photo: 'photo1',
  turns: 1,
  width: 2000,
  height: 1600,
  ring: ring,
  points: inputs,
);

Work sample() => Work(
  Spec(rule: Rule.precision, measure: Spec.mixed, distance: '15'),
  photo: 'photo1',
  turns: 1,
  anchor: anchor(),
);

class _Probe implements VisionAnalyzer {
  late AnalyzeTargetRequest sent;
  double support = 1;
  bool empty = false;

  @override
  Future<AnalyzeTargetResult> analyze(AnalyzeTargetRequest request) async {
    sent = request;
    final a = request.optionalManualAlignment!;
    return AnalyzeTargetResult(
      status: VisionAnalysisStatus.completed,
      engineVersion: 'test',
      provenance: VisionProvenance(
        backend: VisionBackend.openCv,
        abiVersion: 3,
        engineVersion: 'test',
        capabilities: [],
        algorithmVersions: {},
      ),
      registrationResult: VisionRegistrationResult(
        status: VisionRegistrationStatus.registered,
        orderedSourceCornersNormalized: a.orderedSourceCornersNormalized,
        sourceNormalizedToCardMmHomography: a.sourceNormalizedToCardMmHomography,
      ),
      qualityAssessment: VisionQualityAssessment(status: VisionQualityStatus.accepted),
      diagnosticMetrics: {'ring_support': support},
      candidateImpacts: [
        if (!empty)
          VisionCandidateImpact(
            id: 'one',
            sourceImageXNormalized: .48,
            sourceImageYNormalized: .5,
            cardXMm: 40,
            cardYMm: 0,
            estimatedDiameterMm: 5,
            confidenceBand: VisionConfidenceBand.high,
            reasons: [VisionCandidateReason.localContrast],
            boundaryUncertaintyMm: .1,
          ),
      ],
    );
  }

  @override
  Future<void> cancel(String jobId) async {}
  @override
  Future<VisionAnalyzerCapabilities> capabilities() => throw UnimplementedError();
}

void main() {
  test('Off-centre rectangular crop retains true aspect, bounds and roundtrip', () {
    final w = sample();
    expect(w.aligned, isTrue);
    expect(w.copy().aligned, isTrue);
    expect(w.partial, isTrue);
    final matrix = ProjectiveTransform(List<double>.from(w.anchor!['matrix']));
    final origin = matrix.apply(const TransformPoint(.4, .5));
    expect(origin.x, closeTo(0, .001));
    expect(origin.y, closeTo(0, .001));
    final corner = matrix.apply(const TransformPoint(1, 1));
    expect(corner.x, closeTo(300, .001));
    expect(corner.y, closeTo(200, .001));
    final window = visibleWindow(w.spec.rule.target!, w.anchor!)!;
    expect(window.physicalCardWidthMm, closeTo(400, .01));
    expect(window.rings.last.value, 4);
    expect(w.spec.rule.target!.rings.length, 10);
    final persisted = w.copy();
    persisted.anchor!['matrix'][1] = .5;
    expect(persisted.aligned, isFalse);
    persisted.anchor = anchor()..['sideMm'] = 550.0;
    expect(persisted.aligned, isFalse);
    persisted.anchor = anchor()..['points'] = [];
    expect(persisted.aligned, isFalse);
    persisted.anchor = anchor()..['turns'] = 0;
    expect(persisted.aligned, isFalse);
    persisted.anchor = anchor()..['hash'] = 'other';
    expect(persisted.aligned, isFalse);
  });

  test('No scale for impossible, tiny, oblique or overly parallel samples', () {
    for (final invalid in [
      [center, points[1], NormalizedPoint(.4, .6)],
      [center, points[1], NormalizedPoint(.2, .5)],
      [center, points[1], NormalizedPoint(.7, 1.1)],
      [center, center, center],
      [center, NormalizedPoint(.41, .5), NormalizedPoint(.4, .5125)],
    ]) {
      expect(() => anchor(inputs: invalid), throwsFormatException);
    }
    expect(() => anchor(rule: Rule.br50), throwsFormatException);
    expect(() => anchor(rule: Rule.rapid, ring: 2), throwsFormatException);
    expect(() => anchor(ring: 0), throwsFormatException);
  });

  test('Four axis crossings rectify perspective and replay the visible window', () {
    // Horizontal radius of 400 px, vertical radius of 320 px, plus perspective.
    const tilted = [
      center,
      NormalizedPoint(.4 + .2 / 1.05, .5),
      NormalizedPoint(.4, .5 + .2 / 1.02),
      NormalizedPoint(.4 - .2 / .95, .5),
      NormalizedPoint(.4, .5 - .2 / .98),
    ];
    final calibration = anchor(inputs: tilted);
    final w = sample()..anchor = calibration;
    expect(calibration['version'], 2);
    expect(w.copy().aligned, isTrue);
    final matrix = ProjectiveTransform(List<double>.from(calibration['matrix']));
    final ring = matrix.apply(TransformPoint(tilted[2].x, tilted[2].y));
    expect(ring.x, closeTo(0, .001));
    expect(ring.y, closeTo(100, .001));
    final window = visibleWindow(w.spec.rule.target!, calibration)!;
    for (final p in rows(calibration['corners'], NormalizedPoint.fromJson)) {
      expect(p.isInsideImage, isTrue);
      final extreme = matrix.apply(TransformPoint(p.x, p.y));
      expect(extreme.x.abs(), closeTo(window.physicalCardWidthMm / 2, .001));
      expect(extreme.y.abs(), closeTo(window.physicalCardHeightMm / 2, .001));
    }
    final src = matrix.inverse().apply(const TransformPoint(0, 40));
    w.marks.add(Mark(x: 0, y: 40, sourceX: src.x, sourceY: src.y));
    w.refresh();
    expect(reviewed(w).outcome.total, 9);
    w.anchor!['version'] = 1;
    expect(w.aligned, isFalse);
    for (final invalid in [
      [center, ...tilted.skip(1).toList().reversed],
      [const NormalizedPoint(.425, .5), ...tilted.skip(1)],
      [center, const NormalizedPoint(.5, .5), ...tilted.skip(2)],
    ]) {
      expect(() => anchor(inputs: invalid), throwsFormatException);
    }
  });

  test('Score only observed points, preserve explicit misses and block uncertainty', () {
    final w = sample();
    final m = Mark(x: 40, y: 0, sourceX: .48, sourceY: .5, choice: Choice.proposed);
    w.marks.addAll([m, Mark(miss: true)]);
    w.refresh();
    expect(calculateScore(w)?.total, 9);
    expect(calculateScore(w)?.maximum, 20);
    expect(reviewed(w).work.status, PhotoState.checked);
    m.sourceX = .7;
    expect(calculateScore(w), isNull);
    m.sourceX = 1.1;
    expect(calculateScore(w), isNull);
    m.sourceX = .451;
    m.x = 25.5;
    expect(boundaries(w), contains(m.id));
    expect(() => reviewed(w), throwsFormatException);
    m.choice = Choice.checked;
    expect(reviewed(w).outcome.total, 9);
    w.spec.measure = '.22 LR';
    expect(reviewed(w).outcome.total, 10);
  });

  test('Realignment transfers original photo coordinates, requires another review', () {
    final w = sample();
    w.marks.add(Mark(x: 40, sourceX: .48, sourceY: .5));
    alignWork(w, anchor(ring: 8));
    expect(w.pending.single.x, closeTo(30, .01));
    expect(w.pending.single.sourceX, .48);
    expect(calculateScore(w), isNull);
    w.rotate(1);
    expect(w.anchor, isNull);
    expect(w.aligned, isFalse);
  });

  test('Only fully visible rings are sent, window stays distinct from card profile', () async {
    final w = sample();
    final fake = _Probe();
    final analyzer = LocalAnalyzer(engine: fake);
    final a = await analyzer.analyzePhoto('ok', w, File('fake.jpg'));
    expect(a.failure, isNull);
    expect(a.proposal?.total, 9);
    expect(a.anchor, w.anchor);
    expect(a.spec.rule.target!.physicalCardWidthMm, 550);
    expect(fake.sent.targetProfileSnapshot.physicalCardWidthMm, closeTo(400, .01));
    for (final p in fake.sent.optionalManualAlignment!.orderedSourceCornersNormalized) {
      expect(p.x, inInclusiveRange(0, 1));
      expect(p.y, inInclusiveRange(0, 1));
    }
    fake.support = .5;
    final rejected = await analyzer.analyzePhoto('mismatch', w, File('fake.jpg'));
    expect(rejected.failure, isNotNull);
    expect(rejected.proposal, isNull);
    expect(rejected.marks, isEmpty);
    fake
      ..support = 1
      ..empty = true;
    w.marks.add(Mark(x: 40, sourceX: .48, sourceY: .5));
    final empty = await analyzer.analyzePhoto('empty', w, File('fake.jpg'));
    expect(empty.failure, isNotNull);
    expect(w.marks, hasLength(1));
  });

  test('Tight crop allows manual review but no auto-analysis of unseen rings', () async {
    final w = sample()..anchor = anchor(ring: 10);
    expect(w.aligned, isTrue);
    expect(visibleWindow(w.spec.rule.target!, w.anchor!), isNull);
    final attempt = await LocalAnalyzer(engine: _Probe()).analyzePhoto('tiny', w, File('fake.jpg'));
    expect(attempt.failure, contains('twee ringen'));
    expect(attempt.proposal, isNull);
    w.marks.add(Mark(x: 10, sourceX: .48, sourceY: .5));
    w.refresh();
    expect(reviewed(w).outcome.total, 10);
  });
}
