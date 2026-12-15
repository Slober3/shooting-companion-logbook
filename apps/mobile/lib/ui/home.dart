import 'dart:math' as math;

import 'common.dart';
import 'visit.dart';
import 'album.dart';
import '../detection/paper.dart';

Future<void> addVisit(BuildContext context, Logbook book) async {
  await protect(context, () async {
    final v = await book.newVisit();
    if (context.mounted) await showPage<void>(context, VisitScreen(book, v, fresh: true));
  });
}

class Journal extends StatelessWidget {
  const Journal(this.book, this.history, this.openCards, {super.key});
  final Logbook book;
  final VoidCallback history, openCards;
  @override
  Widget build(BuildContext context) {
    final ordered = book.ordered;
    final active = book.visits.toList().reversed.where((v) => !v.closed).firstOrNull;
    final others = ordered.where((v) => v != active).take(4).toList();
    final count = book.cards.where((c) => c.open).length;
    return ListView(
      padding: pad,
      children: [
        Text(
          fullDate(DateTime.now()),
          style: Theme.of(context).textTheme.bodyMedium!
              .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 21),
        if (active != null)
          ActivePanel(book, active)
        else if (count > 0)
          ReviewPanel(book, openCards)
        else if (ordered.isEmpty) ...[
          const WelcomePanel(),
          gap,
          FilledButton.icon(
            onPressed: () => addVisit(context, book),
            icon: const Icon(Icons.add),
            label: const Text('Mijn eerste beurt'),
          ),
          smallGap,
          TextButton.icon(
            onPressed: () => showPage(context, AlbumScreen(book)),
            icon: const Icon(Icons.folder_zip_outlined),
            label: const Text('Bestaande foto’s uit ZIP'),
          ),
        ],
        if (ordered.isNotEmpty) ...[
          if (active != null || count > 0) gap,
          FilledButton.icon(
            onPressed: () => addVisit(context, book),
            icon: const Icon(Icons.add),
            label: const Text('Nieuwe beurt'),
          ),
          if (active != null && count > book.forVisit(active.id).where((c) => c.open).length)
            TextButton.icon(
              onPressed: openCards,
              icon: const Icon(Icons.inbox_outlined),
              label: Text('Alle open kaarten · $count'),
            ),
          gap,
          if (others.isNotEmpty) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Recente beurten', style: heading),
                TextButton(onPressed: history, child: const Text('Alles bekijken')),
              ],
            ),
            for (final v in others) ...[VisitRow(book, v), smallGap],
          ],
        ],
      ],
    );
  }
}

class ReviewPanel extends StatelessWidget {
  const ReviewPanel(this.book, this.openCards, {super.key});
  final Logbook book;
  final VoidCallback openCards;
  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<Sheet>>{};
    for (final c in book.cards.where((c) => c.open)) {
      (grouped[c.visit] ??= []).add(c);
    }
    final queue = [for (final v in book.ordered) ...grouped[v.id] ?? <Sheet>[]];
    final waiting = queue.where((c) => c.inspecting || c.job != null).length;
    final unsure = queue.where((c) => c.work.unresolved).length;
    final ready = queue.where((c) => !c.deferred && !c.inspecting && c.job == null);
    final first = ready.firstOrNull ?? queue.first;
    return Panel(
      color: petrol,
      inset: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('NOG TE CONTROLEREN', style: eyebrow.copyWith(color: mint)),
          smallGap,
          Text(plural(queue.length), style: scoreStyle.copyWith(color: Colors.white)),
          Text(
            [
              plural(grouped.length, 'beurt', 'beurten'),
              if (waiting > 0) '$waiting in verwerking',
              if (unsure > 0) '$unsure onbeslist',
            ].join(' · '),
            style: const TextStyle(color: Colors.white),
          ),
          gap,
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: math.min(10, queue.length),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final card = queue[i];
                final v = book.data.visits[card.visit]!;
                return Semantics(
                  label: '${fmtDate(v.date, year: true)}, ${card.label}',
                  button: true,
                  child: GestureDetector(
                    onTap: () => reviewQueue(context, book, v, start: card),
                    child: Thumbnail(book, card.work.photo, size: 62, turns: card.work.turns),
                  ),
                );
              },
            ),
          ),
          gap,
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: mint, foregroundColor: ink),
            onPressed: () => reviewQueue(
              context,
              book,
              book.data.visits[first.visit]!,
              start: first,
              across: queue,
            ),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Verder controleren'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: openCards,
            child: const Text('Alle open kaarten'),
          ),
        ],
      ),
    );
  }
}

class WelcomePanel extends StatelessWidget {
  const WelcomePanel({super.key});
  @override
  Widget build(BuildContext context) => Panel(
    color: petrol,
    inset: 0,
    child: Stack(
      children: [
        const Positioned.fill(child: CustomPaint(painter: _PaperArt())),
        const Padding(
          padding: EdgeInsets.fromLTRB(23, 24, 24, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SHOOTING COMPANION',
                style: TextStyle(
                  color: mint,
                  letterSpacing: 1.75,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 152),
              Text(
                'Je kaarten op\néén plek.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  height: 1.08,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
              ),
              SizedBox(height: 14),
              Text(
                'Verzamel eerst je foto’s. Kijk de scores na wanneer het jou past.',
                style: TextStyle(color: Color(0xffe6f4ee), height: 1.42, fontSize: 16),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PaperArt extends CustomPainter {
  const _PaperArt();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final center = Offset(size.width * .59, 112);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    for (final r in [80.0, 112.0, 144.0, 176.0, 208.0]) {
      canvas.drawCircle(
        Offset(38, -12),
        r,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x295bd6b6),
      );
    }
    canvas.rotate(-.16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-96, -57, 110, 110), const Radius.circular(9)),
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xff8ad9bd),
    );
    canvas.rotate(.30);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-55, -64, 122, 122), const Radius.circular(8)),
      paint..color = const Color(0xfffdf7df),
    );
    canvas.translate(6, -3);
    canvas.drawCircle(Offset.zero, 27, paint..color = ink);
    for (int i = 1; i <= 8; i++) {
      canvas.drawCircle(
        Offset.zero,
        i * 6.4,
        paint
          ..color = i <= 4 ? const Color(0xffd9ecdb) : ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = .85,
      );
    }
    canvas.rotate(-.14);
    canvas.drawCircle(
      const Offset(53, 34),
      18,
      paint
        ..style = PaintingStyle.fill
        ..color = ochre,
    );
    canvas.drawPath(
      Path()
        ..moveTo(45, 34)
        ..lineTo(51, 40)
        ..lineTo(61, 28),
      paint
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PaperArt oldDelegate) => false;
}

class ActivePanel extends StatelessWidget {
  const ActivePanel(this.book, this.v, {super.key});
  final Visit v;
  final Logbook book;
  @override
  Widget build(BuildContext context) {
    final cards = book.forVisit(v.id);
    final open = cards.where((c) => c.open).length;
    final doubt = cards.where((c) => c.work.unresolved).length;
    final done = cards.where((c) => c.active != null).length;
    final archived = cards.where((c) => c.filed).length;
    void show() => showPage(context, VisitScreen(book, v));
    return Panel(
      color: petrol,
      inset: 20,
      tap: show,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 4,
              children: [
                const Text(
                  'ACTIEVE BEURT',
                  style: TextStyle(
                    color: mint,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.8,
                    fontSize: 12,
                  ),
                ),
                Text(
                  fmtDate(v.date, year: true),
                  style: const TextStyle(color: mint, fontSize: 14),
                ),
              ],
            ),
            gap,
            Text(
              v.title,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -.6),
            ),
            if (cards.isEmpty) ...[
              smallGap,
              const Text('Voeg een foto of een handmatige score toe.'),
            ],
            if (cards.isNotEmpty) ...[
              gap,
              SizedBox(
                height: 66,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: math.min(8, cards.length) + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    if (i >= math.min(8, cards.length)) {
                      return IconButton.outlined(
                        onPressed: show,
                        tooltip: 'Kaarten toevoegen',
                        icon: const Icon(Icons.add, color: Colors.white),
                      );
                    }
                    final card = cards[i];
                    return Semantics(
                      label: 'Kaart ${i + 1}, ${card.label}',
                      button: true,
                      child: GestureDetector(
                        onTap: () => reviewQueue(context, book, v, start: card),
                        child: Stack(
                          children: [
                            Thumbnail(book, card.work.photo, size: 66, turns: card.work.turns),
                            Positioned(
                              right: 2,
                              bottom: 3,
                              child: CircleAvatar(
                                radius: 11,
                                backgroundColor: card.work.unresolved
                                    ? ochre
                                    : card.open
                                    ? Colors.white
                                    : mint,
                                child: Icon(
                                  card.filed
                                      ? Icons.photo_outlined
                                      : card.work.unresolved
                                      ? Icons.question_mark
                                      : card.open
                                      ? Icons.schedule
                                      : Icons.check,
                                  color: ink,
                                  size: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              gap,
              Text(
                '${plural(cards.length)} · $done bevestigd${archived == 0 ? '' : ' · $archived alleen foto'}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              if (done > 0)
                Text(
                  summary(cards),
                  style: const TextStyle(fontSize: 19, color: mint, fontWeight: FontWeight.w800),
                ),
              Text(
                open == 0
                    ? (archived > 0 ? 'Geen open kaarten' : 'Alle kaarten nagekeken')
                    : '$open open${doubt > 0 ? ' · $doubt onbeslist' : ''}',
              ),
              gap,
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: (cards.length - open) / cards.length,
                  minHeight: 5,
                  color: mint,
                  backgroundColor: const Color(0xff31766e),
                ),
              ),
            ],
            const SizedBox(height: 21),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: mint, foregroundColor: ink),
              onPressed: open == 0 ? show : () => reviewQueue(context, book, v),
              icon: Icon(open > 0 ? Icons.fact_check_outlined : Icons.arrow_forward),
              label: Text(open > 0 ? 'Verder controleren' : 'Beurt openen'),
            ),
            if (cards.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: show,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Foto’s toevoegen'),
              ),
          ],
        ),
      ),
    );
  }
}

String summary(List<Sheet> list) {
  final active = list.map((c) => c.active).whereType<Revision>().toList();
  if (active.isEmpty) return 'Geen bevestigde score';
  if (active.length > 1 &&
      (active.first.cohort == null || active.map((r) => r.cohort).toSet().length != 1)) {
    return '${active.length} bevestigd · verschillende groepen';
  }
  final a = active.fold(0, (sum, r) => sum + r.outcome.total);
  final b = active.fold(0, (sum, r) => sum + r.outcome.maximum);
  return '$a/$b  ·  ${pct(a * 100 / b)}';
}

class VisitRow extends StatelessWidget {
  const VisitRow(this.book, this.visit, {super.key, this.selection});
  final Logbook book;
  final Visit visit;
  final List<Sheet>? selection;
  @override
  Widget build(BuildContext context) {
    final list = selection ?? book.forVisit(visit.id);
    final open = list.where((c) => c.open).length;
    final first = list.where((c) => c.work.photo != null).firstOrNull ?? list.firstOrNull;
    final choices = {
      for (final c in list)
        if ((c.active?.work.spec ?? c.work.spec).rule.known)
          (c.active?.work.spec ?? c.work.spec).title
        else if (suggestion(c) != null)
          'Voorstel · ${suggestion(c)!.name}',
    };
    final detail = choices.length == 1
        ? choices.first
        : choices.isNotEmpty
        ? 'Meerdere kaarttypen'
        : null;
    final done = list.where((c) => c.active != null).length;
    final waiting = list.where((c) => c.inspecting || c.job != null).length;
    final date = fmtDate(visit.date, year: true);
    return Panel(
      tap: () => showPage(context, VisitScreen(book, visit)),
      inset: 13,
      child: Row(
        children: [
          Thumbnail(book, first?.work.photo, size: 62, turns: first?.work.turns ?? 0),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  visit.place.trim().isEmpty ? date : '$date · ${visit.title}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (detail != null) Text(detail, style: Theme.of(context).textTheme.bodyMedium),
                Text(
                  [
                    if (list.isEmpty) 'Leeg concept' else plural(list.length),
                    if (waiting > 0) '$waiting in verwerking' else if (open > 0) '$open open',
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (done > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    summary(list),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 19),
        ],
      ),
    );
  }
}
