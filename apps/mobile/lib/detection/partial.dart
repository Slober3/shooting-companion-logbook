import 'dart:math' as math;

import 'package:shooting_companion_domain/domain.dart' show TargetProfile;
import 'package:shooting_companion_photo_geometry/photo_geometry.dart';
import 'package:shooting_companion_vision_api/vision_api.dart';

import '../domain/profile.dart';

/// The four stored corners delimit an actual, centred rectangular patch of the
/// photo. They are never extrapolated corners of the missing paper.
Json circleAlignment({
  required Rule rule,
  required String photo,
  required int turns,
  required int width,
  required int height,
  required int ring,
  required List<NormalizedPoint> points,
}) {
  final target = rule.target;
  if (target == null || !{'precision', 'rapid'}.contains(rule.key) || target.bulls.isNotEmpty) {
    throw const FormatException('Kies een ronde ISSF-kaart.');
  }
  final zone = target.rings.where((z) => z.value == ring).firstOrNull;
  if (zone == null ||
      photo.isEmpty ||
      turns < 0 ||
      turns > 3 ||
      width < 200 ||
      height < 200 ||
      width > 65535 ||
      height > 65535) {
    throw const FormatException('Controleer de foto en de gekozen ring.');
  }
  if ((points.length != 3 && points.length != 5) ||
      points.any((p) => !p.isFinite || !p.isInsideImage)) {
    throw const FormatException('Duid het midden en twee punten op dezelfde ring aan.');
  }
  if (points.length == 5) {
    try {
      return {
        'method': 'cirkel',
        'version': 2,
        'hash': photo,
        'turns': turns,
        'rule': rule.version,
        'ring': ring,
        'width': width,
        'height': height,
        'points': points.map((p) => p.toJson()).toList(),
        ..._perspective(target, points, zone.outerDiameterMm / 2, width, height),
      };
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('Controleer de vier assen. Gebruik anders de papierhoeken.');
    }
  }
  final c = points.first;
  final a = TransformPoint((points[1].x - c.x) * width, (points[1].y - c.y) * height);
  final b = TransformPoint((points[2].x - c.x) * width, (points[2].y - c.y) * height);
  const origin = TransformPoint(0, 0);
  final r1 = a.distanceTo(origin), r2 = b.distanceTo(origin);
  final radius = (r1 + r2) / 2;
  final margin = math.min(width * math.min(c.x, 1 - c.x), height * math.min(c.y, 1 - c.y));
  if (radius < math.max(60, math.min(width, height) * .075) || margin < 32) {
    throw const FormatException(
      'Kies een grotere ring of een foto met meer detail rond het midden.',
    );
  }
  if ((a.x * b.x + a.y * b.y).abs() > .36 * r1 * r2) {
    throw const FormatException('Kies het tweede ringpunt een kwartcirkel verder.');
  }
  final spread = (r1 - r2).abs() / radius;
  if (spread > .05) {
    throw const FormatException(
      'De afstanden verschillen. Controleer het midden of gebruik een rechtere foto.',
    );
  }
  final mmPerPixel = zone.outerDiameterMm / (2 * radius);
  final sx = width * mmPerPixel, sy = height * mmPerPixel;
  final half = math.min(
    margin * mmPerPixel,
    math.min(target.physicalCardWidthMm, target.physicalCardHeightMm) / 2,
  );
  final dx = half / sx, dy = half / sy;
  final corners = [
    NormalizedPoint(c.x - dx, c.y - dy),
    NormalizedPoint(c.x + dx, c.y - dy),
    NormalizedPoint(c.x + dx, c.y + dy),
    NormalizedPoint(c.x - dx, c.y + dy),
  ];
  return {
    'method': 'cirkel',
    'version': 1,
    'hash': photo,
    'turns': turns,
    'rule': rule.version,
    'ring': ring,
    'width': width,
    'height': height,
    'points': points.map((p) => p.toJson()).toList(),
    'matrix': <double>[sx, 0, -sx * c.x, 0, sy, -sy * c.y, 0, 0, 1],
    'corners': [
      for (final p in corners) {'x': p.x.clamp(0, 1).toDouble(), 'y': p.y.clamp(0, 1).toDouble()},
    ],
    'sideMm': half * 2,
    // Lower bound for manual scale error, not a measured confidence interval.
    'relativeError': math.max(.01, spread / 2 + 1 / radius),
  };
}

/// Four printed axis crossings determine the mapping. The independently
/// indicated centre must agree with it. Never fit a perspective from just
/// a circle outline, whose axis crossings are otherwise ambiguous.
Json _perspective(
  TargetProfile target,
  List<NormalizedPoint> points,
  double radius,
  int width,
  int height,
) {
  final c = points.first;
  final vectors = [
    for (final p in points.skip(1)) TransformPoint((p.x - c.x) * width, (p.y - c.y) * height),
  ];
  final lengths = vectors.map((v) => v.distanceTo(const TransformPoint(0, 0))).toList();
  final least = lengths.reduce(math.min);
  if (least < math.max(60, .075 * math.min(width, height)) ||
      lengths.reduce(math.max) > 1.65 * least) {
    throw const FormatException(
      'Kies een grotere ring of gebruik de papierhoeken bij sterke vervorming.',
    );
  }
  for (int i = 0; i < 4; i++) {
    final j = (i + 1) % 4;
    final a = vectors[i], b = vectors[j];
    if (a.x * b.y - a.y * b.x < .78 * lengths[i] * lengths[j]) {
      throw const FormatException(
        'Volg de cijferassen rechts, onder, links en boven op dezelfde ring.',
      );
    }
  }
  final source = [for (final p in points.skip(1)) TransformPoint(p.x, p.y)];
  final transform = ProjectiveTransform.fromPointPairs(
    source: source,
    destination: [
      TransformPoint(radius, 0),
      TransformPoint(0, radius),
      TransformPoint(-radius, 0),
      TransformPoint(0, -radius),
    ],
  );
  final centreError =
      transform.apply(TransformPoint(c.x, c.y)).distanceTo(const TransformPoint(0, 0)) / radius;
  if (centreError > .05) {
    throw const FormatException(
      'Het midden komt niet overeen. Schuif de punten op de gedrukte assen.',
    );
  }
  final inverse = transform.inverse();
  final maxSide = math.min(target.physicalCardWidthMm, target.physicalCardHeightMm);
  List<TransformPoint> square(double r) => [
    TransformPoint(-r, -r),
    TransformPoint(r, -r),
    TransformPoint(r, r),
    TransformPoint(-r, r),
  ];
  // Keep the projective horizon well outside the photograph AND the entire
  // printed diagram, including the off-screen portions drawn by the painter.
  void finite(List<double> m, Iterable<TransformPoint> extent) {
    for (final p in extent) {
      final d = m[6] * p.x + m[7] * p.y + m[8];
      if (!d.isFinite || d < .2) {
        throw const FormatException('Te veel perspectief. Gebruik de vier papierhoeken.');
      }
    }
  }

  finite(transform.matrix, square(.5).map((p) => TransformPoint(p.x + .5, p.y + .5)));
  finite(inverse.matrix, square(maxSide / 2));
  List<NormalizedPoint> mapped(double r) =>
      square(r).map(inverse.apply).map((p) => NormalizedPoint(p.x, p.y)).toList();
  // Largest card-centred square whose four projected corners are in frame.
  double lo = 0, hi = maxSide / 2;
  for (int n = 0; n < 22; n++) {
    final r = (lo + hi) / 2;
    if (mapped(r).every((p) => p.isInsideImage)) {
      lo = r;
    } else {
      hi = r;
    }
  }
  if (lo < radius * .4) throw const FormatException('Controleer de positie van het midden.');
  return {
    'matrix': transform.matrix,
    'corners': mapped(lo).map((p) => p.toJson()).toList(),
    'sideMm': lo * 2,
    'relativeError': math.max(.02, centreError + 1 / least),
  };
}

/// Repeat the geometric checks when reading the database or a backup. A valid
/// matrix alone does not demonstrate which visible scale reference was chosen.
bool validCircleAlignment(Rule rule, Json a) {
  try {
    if (a['method'] != 'cirkel') return false;
    final expected = circleAlignment(
      rule: rule,
      photo: a['hash'],
      turns: a['turns'],
      width: a['width'],
      height: a['height'],
      ring: a['ring'],
      points: rows(a['points'], NormalizedPoint.fromJson),
    );
    bool same(dynamic x, dynamic y) => x is num && x.isFinite && (x - (y as num)).abs() < 1e-8;
    final matrix = a['matrix'] as List, corners = a['corners'] as List;
    return a['version'] == expected['version'] &&
        a['rule'] == expected['rule'] &&
        same(a['sideMm'], expected['sideMm']) &&
        same(a['relativeError'], expected['relativeError']) &&
        matrix.length == 9 &&
        corners.length == 4 &&
        matrix.indexed.every((e) => same(e.$2, expected['matrix'][e.$1])) &&
        corners.indexed.every(
          (e) => ['x', 'y'].every(
            (k) => same(e.$2[k], expected['corners'][e.$1][k]) && e.$2[k] >= 0 && e.$2[k] <= 1,
          ),
        );
  } on Object {
    return false;
  }
}

/// Analysis uses a window centred on the printed circles. The score engine
/// always keeps the original unmodified rule snapshot.
TargetProfile? visibleWindow(TargetProfile target, Json a) {
  final side = (a['sideMm'] as num).toDouble();
  final rings = target.rings.where((r) => r.outerDiameterMm + 4 <= side).toList();
  if (rings.length < 2) return null;
  return TargetProfile.fromJson({
    ...target.toJson(),
    'physicalCardWidthMm': side,
    'physicalCardHeightMm': side,
    'rings': rings.map((r) => r.toJson()).toList(),
    'blackOuterDiameterMm': null,
  });
}

bool registrationFits(Json a, VisionRegistrationResult reg, double? support) {
  final m = reg.sourceNormalizedToCardMmHomography;
  if (m == null ||
      !m.every((x) => x.isFinite) ||
      support == null ||
      !support.isFinite ||
      support < .8) {
    return false;
  }
  final reference = a['matrix'] as List;
  return m.indexed.every((e) => (e.$2 - (reference[e.$1] as num)).abs() < .02);
}
