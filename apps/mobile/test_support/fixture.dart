import 'dart:io';

import 'package:image/image.dart' as im;
import 'package:path/path.dart' as p;
import 'package:shooting_companion_logbook/domain/models.dart';

im.Color gray(int i) => im.ColorRgb8(i, i, i);

/// Only a raster and the chosen profile cross the detector boundary.
/// No synthetic corners, count or proposed locations are passed to OpenCV.
Future<File> fixture(Directory dir, Rule rule, {bool blank = false, int offset = 0}) async {
  final t = rule.target!;
  const scale = 4.0, margin = 88;
  final w = (t.physicalCardWidthMm * scale).round(), h = (t.physicalCardHeightMm * scale).round();
  final img = im.Image(width: w + margin * 2, height: h + margin * 2);
  im.fill(img, color: gray(64));
  im.fillRect(
    img,
    x1: margin,
    y1: margin,
    x2: w + margin - 1,
    y2: h + margin - 1,
    color: gray(226),
  );
  final centers = t.bulls.isEmpty
      ? [(0.0, 0.0)]
      : t.bulls.map((b) => (b.centerXMm, b.centerYMm)).toList();
  for (final center in centers) {
    final x = margin + w ~/ 2 + (center.$1 * scale).round(),
        y = margin + h ~/ 2 + (center.$2 * scale).round();
    final black = t.blackOuterDiameterMm ?? 0;
    if (black > 0) {
      im.fillCircle(img, x: x, y: y, radius: (black * scale / 2).round(), color: gray(28));
    }
    for (final ring in t.rings) {
      im.drawCircle(
        img,
        x: x,
        y: y,
        radius: (ring.outerDiameterMm * scale / 2).round(),
        color: gray(ring.outerDiameterMm <= black ? 168 : 80),
        antialias: true,
      );
    }
    if (!blank) {
      final hx = x + (rule.isBr ? 0 : 152 + offset), hy = y + (rule.isBr ? 0 : 64);
      im.fillCircle(img, x: hx, y: hy, radius: 13, color: gray(250));
      im.fillCircle(img, x: hx, y: hy, radius: 9, color: gray(5));
    }
  }
  return File(p.join(dir.path, '${rule.key}-$blank-$offset.png'))
      .writeAsBytes(im.encodePng(img, level: 1));
}
