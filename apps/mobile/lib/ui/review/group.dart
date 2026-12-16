import 'dart:math' as math;

import 'package:shooting_companion_domain/domain.dart' show TargetBullRole;

import '../common.dart';

/// Two distinct spaces. A mark on a raw photograph never gets physical units.
/// All dimensions in the image space use the same reference width, also for y.
class GroupCloud {
  GroupCloud(Work work) {
    final rule = work.spec.rule;
    final aligned = work.aligned;
    final physical = aligned && work.status != PhotoState.blocked && rule.supported;
    inMillimetres = physical;
    final aspect = work.photoAspect;
    final raw =
        work.photo != null &&
        !aligned &&
        !rule.isBr &&
        aspect != null &&
        aspect.isFinite &&
        aspect > 0;
    for (final m in work.marks) {
      if (rule.isBr && rule.target?.bullById(m.bull)?.role == TargetBullRole.sighter) {
        continue;
      }
      if (!m.accepted) {
        if (m.choice == Choice.pending) pending++;
        continue;
      }
      if (m.miss) {
        misses += m.count;
        continue;
      }
      Offset? p;
      if (physical) {
        if (rule.isBr) {
          final bull = rule.target!.bullAt(m.x, m.y);
          if (bull?.role == TargetBullRole.sighter) continue;
          if (bull != null && (m.bull == null || m.bull == bull.id)) {
            p = Offset(m.x - bull.centerXMm, m.y - bull.centerYMm);
          }
        } else {
          p = Offset(m.x, m.y);
        }
      } else if (raw) {
        final x = m.sourceX, y = m.sourceY;
        if (x != null && y != null && x >= 0 && x <= 1 && y >= 0 && y <= 1) {
          p = Offset(x * 100, y * 100 / aspect);
        }
      }
      if (p == null || !p.isFinite) {
        skipped += m.count;
        continue;
      }
      count += m.count;
      points[p] = (points[p] ?? 0) + m.count;
    }
  }

  final points = <Offset, int>{};
  int count = 0, misses = 0, pending = 0, skipped = 0;
  late final bool inMillimetres;
  bool get measurable => points.length >= 2;

  // Defer all pairwise work until the user actually opens the panel.
  late final bounds = points.keys.fold<Rect?>(null, (bounds, p) {
    final rect = Rect.fromPoints(p, p);
    return bounds?.expandToInclude(rect) ?? rect;
  });
  late final centroid = count == 0
      ? null
      : points.entries.fold(Offset.zero, (sum, p) => sum + p.key * p.value.toDouble()) /
            count.toDouble();
  late final meanRadius = !measurable
      ? null
      : points.entries.fold<double>(0, (sum, p) => sum + (p.key - centroid!).distance * p.value) /
            count;
  double? get width => measurable ? bounds!.width : null;
  double? get height => measurable ? bounds!.height : null;
  double? get diameter => farthest?.distance;
  late final farthest = _farthestPair();

  ({Offset a, Offset b, double distance})? _farthestPair() {
    if (!measurable) return null;
    final dots = points.keys.toList();
    Offset a = dots.first, b = dots.last;
    var best = 0.0;
    for (int i = 0; i < dots.length - 1; i++) {
      for (int j = i + 1; j < dots.length; j++) {
        final d = (dots[i] - dots[j]).distanceSquared;
        if (d > best) {
          best = d;
          a = dots[i];
          b = dots[j];
        }
      }
    }
    return (a: a, b: b, distance: math.sqrt(best));
  }

  String size(double value) {
    final s = value > 0 && value < .05 ? '< 0,1' : value.toStringAsFixed(1).replaceFirst('.', ',');
    return inMillimetres ? '$s mm' : '$s%';
  }
}

class GroupPanel extends StatelessWidget {
  const GroupPanel(this.work, {super.key});
  final Work work;

  @override
  Widget build(BuildContext context) {
    if (work.marks.isEmpty) return const SizedBox.shrink();
    final data = GroupCloud(work);
    if (data.count + data.misses + data.skipped == 0) return const SizedBox.shrink();
    final sub = [
      '${data.count} met positie',
      if (data.misses > 0) plural(data.misses, 'misser', 'missers'),
      if (data.pending > 0) '${data.pending} in twijfel',
    ].join(' · ');
    return Panel(
      inset: 4,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        shape: const Border(),
        collapsedShape: const Border(),
        title: const Text('Groepering', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub, style: Theme.of(context).textTheme.bodySmall),
        children: [Builder(builder: (ctx) => _details(ctx, data))],
      ),
    );
  }

  Widget _details(BuildContext context, GroupCloud data) {
    final theme = Theme.of(context);
    final group = data.farthest;
    final note = [
      if (work.spec.rule.isBr && data.inMillimetres)
        'De wedstrijdroosjes zijn over elkaar gelegd. Proefroosjes blijven buiten de groep.',
      if (work.partial && data.inMillimetres)
        'Deelfoto met handmatig ingestelde schaal. De maten zijn indicatief.',
      if (group != null && !data.inMillimetres)
        'Alle maten zijn percentages van de fotobreedte. Een andere uitsnede verandert de schaal.',
      if (data.count > data.points.length)
        'Een grotere stip bundelt meerdere markeringen op één plaats.',
      if (data.skipped > 0) '${data.skipped} zonder bruikbare positie. Controleer de uitlijning.',
      if (data.misses > 0 || data.pending > 0)
        'Missers en twijfelgevallen blijven buiten de berekening.',
    ].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (group == null)
          const Text('Voor spreiding zijn minstens twee verschillende posities nodig.')
        else ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: .42),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Semantics(
              image: true,
              label: '${data.count} op ${data.points.length} verschillende plaatsen',
              child: CustomPaint(
                size: const Size(double.infinity, 154),
                painter: _Dots(data, theme.colorScheme),
              ),
            ),
          ),
          smallGap,
          Text(
            'Grootste afstand · ${data.size(group.distance)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text('Breedte ${data.size(data.width!)} · hoogte ${data.size(data.height!)}'),
          Text('Gemiddelde afstand tot het groepscentrum · ${data.size(data.meanRadius!)}'),
        ],
        if (note.isNotEmpty) ...[smallGap, Text(note, style: theme.textTheme.bodySmall)],
      ],
    );
  }
}

class _Dots extends CustomPainter {
  _Dots(this.data, this.colors);
  final GroupCloud data;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final pair = data.farthest;
    if (pair == null || size.shortestSide <= 32) return;
    final center = data.bounds!.center;
    final scale = math.min((size.width - 32) / data.width!, (size.height - 32) / data.height!);
    if (!scale.isFinite) return;
    Offset project(Offset p) => size.center(Offset.zero) + (p - center) * scale;
    final pen = Paint()
      ..color = colors.primary.withValues(alpha: .36)
      ..strokeWidth = 2;
    canvas.drawLine(project(pair.a), project(pair.b), pen);
    for (final entry in data.points.entries) {
      final dot = project(entry.key);
      final radius = math.min(10.0, 3.5 + 2 * math.sqrt(entry.value));
      canvas.drawCircle(dot, radius + 1.5, pen..color = colors.surface);
      canvas.drawCircle(dot, radius, pen..color = colors.primary);
    }
  }

  @override
  bool shouldRepaint(_Dots old) => data != old.data || colors != old.colors;
}
