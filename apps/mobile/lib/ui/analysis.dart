import 'dart:math' as math;

import 'common.dart';
import 'history.dart';
import 'review.dart';
import 'review/group.dart';
import 'journal/visit_time.dart';
import '../reporting/reports.dart';

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen(this.book, {super.key, required this.filter});
  final Logbook book;
  final Filter filter;
  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  Filter get filter => widget.filter;
  String? cohort;
  void refresh() => setState(() {});
  @override
  Widget build(BuildContext context) {
    final book = widget.book, history = History(book.ordered, book.cards, filter);
    final reports = calculateReports(history.entries);
    final groups = reports.groups;
    final selected = groups.containsKey(cohort) ? cohort : groups.keys.firstOrNull;
    final trend = groups[selected];
    final visible = history.results;
    final visits = {for (final e in history.entries) e.visit};
    final stamp = DateTime.now();
    final times = visits.map((v) => v.durationAt(stamp)).whereType<Duration>().toList();
    return ListView(
      padding: pad,
      children: [
        Filters(history, filter, refresh, search: false),
        smallGap,
        if (history.entries.isEmpty)
          Notice(
            book.cards.isEmpty
                ? 'Voeg een kaart toe om de eerste resultaten te bekijken.'
                : 'Geen kaarten voor deze selectie. Probeer andere filters.',
          ),
        if (history.entries.isNotEmpty) ...[
          Panel(
            inset: 4,
            child: ListTile(
              title: Text(
                [
                  plural(visits.length, 'beurt', 'beurten'),
                  plural(history.entries.length),
                ].join(' · '),
              ),
              subtitle: Text(
                [
                  plural(history.confirmed.length, 'score', 'scores'),
                  if (visible.length > history.confirmed.length)
                    '${visible.length - history.confirmed.length} met alleen posities',
                  if (times.isNotEmpty)
                    timeSpan(times.fold(Duration.zero, (a, b) => a + b)) +
                        (times.length == visits.length
                            ? ''
                            : ' voor ${plural(times.length, 'beurt', 'beurten')}'),
                ].join(' · '),
              ),
              onTap: visible.isEmpty
                  ? null
                  : () => showPage(context, CardList(book, visible, title: 'Scores en posities')),
              trailing: visible.isEmpty ? null : const Icon(Icons.chevron_right),
            ),
          ),
          smallGap,
          if (trend != null) ...[
            if (groups.length > 1)
              OutlinedButton.icon(
                onPressed: () async {
                  final id = await menu<String>(context, 'Vergelijkbare kaarten', [
                    for (final group in groups.entries)
                      (
                        group.key,
                        '${group.value.title}\n${group.value.entries.first.spec.rule.edition} · ${plural(group.value.entries.length)}',
                        Icons.layers_outlined,
                      ),
                  ]);
                  if (mounted && id != null) setState(() => cohort = id);
                },
                icon: const Icon(Icons.swap_horiz),
                label: Text('Andere groep · ${groups.length} beschikbaar'),
              ),
            smallGap,
            TrendPanel(book, trend, key: ValueKey(selected)),
          ],
          if (visible.isNotEmpty) ...[
            gap,
            Row(
              children: [
                const Expanded(child: Text('Laatste kaarten', style: heading)),
                if (visible.length > 3)
                  TextButton(
                    onPressed: () =>
                        showPage(context, CardList(book, visible, title: 'Scores en posities')),
                    child: const Text('Alles'),
                  ),
              ],
            ),
            smallGap,
            Panel(
              inset: 2,
              child: Column(children: [for (final e in visible.take(3)) _RecentCard(book, e)]),
            ),
          ] else
            const Notice('Bewaar een score of markeer de posities op een foto.'),
          if (trend != null && trend.visits > 1) ...[
            smallGap,
            CompareVisits(book, trend, key: ValueKey('compare-$selected')),
          ],
        ],
        if (history.entries.isNotEmpty && book.photoAnalysisEnabled) ...[
          gap,
          const Text('Fotocontrole', style: heading),
          smallGap,
          Text(
            'Alle kaarten binnen de filters · ${plural(history.entries.length)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          smallGap,
          Panel(
            inset: 6,
            child: ExpansionTile(
              leading: const Icon(Icons.difference_outlined),
              shape: const Border(),
              title: const Text('Voorstel en controle'),
              subtitle: Text(
                '${reports.pairs.length} vergelijkbaar · ${reports.unresolved} onbeslist'
                '${reports.differentMaximum.isEmpty ? '' : ' · ${reports.differentMaximum.length} ander maximum'}',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (reports.allReviews.isEmpty)
                  const Text('Nog geen volledig voorstel met bijbehorende fotobevestiging.')
                else ...[
                  if (reports.pairs.isNotEmpty) ...[
                    Text('${reports.unchanged} keer dezelfde score'),
                    Text(
                      '${formatNumber(double.parse(reports.average!.toStringAsFixed(2)))} procentpunt gemiddelde absolute afwijking',
                    ),
                  ],
                  if (reports.differentMaximum.isNotEmpty) ...[
                    smallGap,
                    Text(
                      '${plural(reports.differentMaximum.length)} met een gewijzigd maximum. De correcties tellen mee. De scores blijven buiten de gemiddelde afwijking.',
                    ),
                  ],
                  smallGap,
                  Text(
                    '${reports.added} toegevoegd · ${reports.removed} uitgesloten · ${reports.moved} verplaatst',
                  ),
                  for (final pair in reports.allReviews.take(4))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${fmtDate(pair.entry.visit.date)} · kaart ${pair.entry.number}'),
                      subtitle: Text('${pair.trial.proposal} → ${pair.review.outcome}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showPage(context, ReviewHistory(pair.entry.card)),
                    ),
                  if (reports.allReviews.length > 4)
                    TextButton(
                      onPressed: () => showPage(
                        context,
                        AttemptList('Voorstel en controle', [
                          for (final pair in reports.allReviews) pair.entry,
                        ], pairs: reports.allReviews.toList()),
                      ),
                      child: const Text('Alle vergelijkingen bekijken'),
                    ),
                ],
                smallGap,
                const Text(
                  'We vergelijken het eerste volledige voorstel met de eerste fotobevestiging bij hetzelfde maximum. Handmatige totalen en latere wijzigingen blijven buiten de vergelijking.',
                  style: TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
          smallGap,
          Panel(
            inset: 6,
            child: ExpansionTile(
              leading: const Icon(Icons.image_search_outlined),
              shape: const Border(),
              initiallyExpanded: trend == null && reports.attempted > 0,
              title: const Text('Fotoproblemen'),
              subtitle: Text('${reports.affected} van ${plural(reports.attempted)} met melding'),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Alleen de eerste fotopoging per kaart telt. Eén foto kan meerdere meldingen hebben.',
                  style: TextStyle(fontSize: 14),
                ),
                if (reports.attempted == 0) ...[smallGap, const Text('Nog geen foto’s verwerkt.')],
                for (final item
                    in (reports.problems.entries.toList()
                      ..sort((a, b) => b.value.length.compareTo(a.value.length))))
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    title: Text('${item.key} · ${item.value.length}'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        smallGap,
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: LinearProgressIndicator(
                            color: Theme.of(context).colorScheme.primary,
                            minHeight: 6,
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            value: item.value.length / reports.attempted,
                            semanticsLabel: '${item.value.length} van ${reports.attempted}',
                          ),
                        ),
                        smallGap,
                        Text(photoTip(item.key)),
                      ],
                    ),
                    children: [
                      for (final e in item.value.take(5))
                        ListTile(
                          title: Text('${fmtDate(e.visit.date)} · ${e.title}'),
                          leading: Thumbnail(
                            book,
                            e.card.work.photo,
                            size: 44,
                            turns: e.card.work.turns,
                          ),
                          onTap: () => showPage(context, ReviewScreen(book, e.card)),
                        ),
                      if (item.value.length > 5)
                        TextButton(
                          onPressed: () =>
                              showPage(context, AttemptList(item.key, item.value, book: book)),
                          child: Text('Alle ${plural(item.value.length)} bekijken'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

String photoTip(String issue) => switch (issue) {
  'Onscherpte' || 'Te weinig detail' => 'Maak een scherpere foto of kies het origineel.',
  'Mogelijke reflectie' || 'Overbelichting' => 'Gebruik gelijkmatig licht zonder reflectie.',
  'Controleer papierranden' ||
  'Afgesneden rand' ||
  'Mogelijk afgesneden kaart' => 'Zorg dat alle vier de hoeken in beeld staan.',
  'Controleer de draaiing' => 'Open de foto en draai ze zo nodig een kwartslag.',
  'Controleer gekleurde vlakken' =>
    'Kijk of stickers of andere kleuren een deel van de kaart bedekken.',
  'Kaarttype onzeker' => 'Kies zelf een kaarttype of bewaar de foto zonder score.',
  'Mogelijke overlap' ||
  'Twijfel bij markeringen' => 'Vergroot de foto en laat onduidelijke details open.',
  'Analyse mislukt' || 'Onleesbare foto' => 'Controleer of het lokale bestand nog leesbaar is.',
  _ => 'Controleer het gekozen kaarttype en de uitlijning.',
};

class TrendPanel extends StatelessWidget {
  const TrendPanel(this.book, this.trend, {super.key});
  final Logbook book;
  final Trend trend;
  @override
  Widget build(BuildContext context) {
    final points = trend.entries;
    final spec = points.first.spec;
    final colors = Theme.of(context).colorScheme;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SCOREVERLOOP', style: eyebrow.copyWith(color: colors.primary)),
          smallGap,
          Text(trend.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          gap,
          Text(pct(trend.percent), style: scoreStyle),
          Text(
            '${trend.total} / ${trend.maximum} · ${plural(points.length)} · ${plural(trend.visits, 'beurt', 'beurten')}',
          ),
          gap,
          if (points.length > 1)
            Semantics(
              label: 'Scoreverloop per kaart. Alle cijfers staan onder Bekijk kaarten.',
              child: LayoutBuilder(
                builder: (ctx, box) => GestureDetector(
                  onTapUp: (event) {
                    final index = Chart.nearest(points, box.maxWidth, event.localPosition.dx);
                    showPage(context, ReviewScreen(book, points[index].card));
                  },
                  child: CustomPaint(size: Size(box.maxWidth, 158), painter: Chart(points, colors)),
                ),
              ),
            )
          else
            const Text('Eén resultaat. Vanaf twee vergelijkbare kaarten zie je het verloop.'),
          smallGap,
          OutlinedButton.icon(
            onPressed: () => showPage(context, CardList(book, points.reversed.toList())),
            icon: const Icon(Icons.view_list_outlined),
            label: const Text('Bekijk kaarten'),
          ),
          smallGap,
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            title: const Text('Hoe is dit berekend?'),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Elk punt staat voor één kaart. Het percentage is de som van de scores gedeeld door de som van de maxima.',
              ),
              if (spec.rule.edition.isNotEmpty)
                Text(spec.rule.edition, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard(this.book, this.entry);
  final Logbook book;
  final Entry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry, o = e.active?.outcome;
    final note = e.comparisonNote;
    final heading = o == null
        ? plural(e.result.accepted.length, 'positie', 'posities')
        : o.maximum == null
        ? plural(o.total, 'punt', 'punten')
        : '$o · ${pct(o.percent!)}';
    return ListTile(
      title: Text(
        heading,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      subtitle: Text(
        [
          '${fmtDate(e.visit.date)} · kaart ${e.number}',
          if (note != null) note else e.spec.title,
        ].join(' · '),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showPage(context, ReviewScreen(book, e.card)),
    );
  }
}

class CardList extends StatelessWidget {
  const CardList(this.book, this.entries, {super.key, this.title = 'Kaarten in deze groep'});
  final String title;
  final Logbook book;
  final List<Entry> entries;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListenableBuilder(
      listenable: book,
      builder: (_, _) => ListView.builder(
        padding: pad,
        itemCount: entries.length,
        itemBuilder: (context, i) {
          final e = entries[i], o = e.active?.outcome;
          if (book.data.cards[e.card.id] != e.card) return const SizedBox.shrink();
          final row = ListTile(
            leading: Thumbnail(book, e.result.photo, size: 44, turns: e.result.turns),
            title: Text('${fmtDate(e.visit.date, year: true)} · kaart ${e.number}'),
            subtitle: Text(
              o == null
                  ? 'Posities zonder score'
                  : [
                      if (o.maximum == null) plural(o.total, 'punt', 'punten') else '$o',
                      if (o.percent != null) pct(o.percent!),
                      e.active!.method,
                      ?e.comparisonNote,
                    ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showPage(context, ReviewScreen(book, e.card)),
          );
          if (e.result.marks.isEmpty) return row;
          return Column(
            key: ValueKey(e.active?.id ?? e.card.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [row, GroupPanel(e.result), smallGap],
          );
        },
      ),
    ),
  );
}

class Chart extends CustomPainter {
  Chart(this.items, this.colors);
  final List<Entry> items;
  final ColorScheme colors;
  static double x(List<Entry> items, double width, int i) {
    // Exactly one step per card, including several on the same calendar day.
    final position = i / (items.length - 1);
    return 40 + math.max(1, width - 52) * position;
  }

  static int nearest(List<Entry> items, double width, double dx) {
    int best = 0;
    for (int i = 1; i < items.length; i++) {
      if ((x(items, width, i) - dx).abs() < (x(items, width, best) - dx).abs()) best = i;
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 1
      ..color = colors.outlineVariant;
    void label(String s, double dx, double dy, {bool right = false}) {
      final p = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: s,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
      )..layout();
      p.paint(canvas, Offset(right ? dx - p.width : dx, dy));
      p.dispose();
    }

    final minScore = items.map((e) => e.active!.outcome.percent!).reduce(math.min);
    final bottom = math.min(80, (minScore / 10).floor() * 10);
    double y(double value) => 12 + 112 * (100 - value) / (100 - bottom);
    for (final tick in [100, (100 + bottom) ~/ 2, bottom]) {
      final yy = y(tick.toDouble());
      canvas.drawLine(Offset(36, yy), Offset(size.width - 6, yy), paint);
      label('$tick%', 0, yy - 7);
    }
    final dots = [
      for (final (i, e) in items.indexed)
        Offset(x(items, size.width, i), y(e.active!.outcome.percent!)),
    ];
    final path = Path()..addPolygon(dots, false);
    final shade = Path.from(path)
      ..lineTo(dots.last.dx, 124)
      ..lineTo(dots.first.dx, 124)
      ..close();
    canvas.drawPath(
      shade,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.primary.withValues(alpha: .21), colors.primary.withValues(alpha: .01)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.primary
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.7,
    );
    for (final dot in dots) {
      canvas.drawCircle(dot, items.length > 50 ? 1.6 : 4.7, Paint()..color = colors.primary);
      if (items.length <= 50) canvas.drawCircle(dot, 2, Paint()..color = colors.surface);
    }
    label(fmtDate(items.first.visit.date), 32, 137);
    label(fmtDate(items.last.visit.date), size.width, 137, right: true);
  }

  @override
  bool shouldRepaint(Chart oldDelegate) => true;
}

class CompareVisits extends StatefulWidget {
  const CompareVisits(this.book, this.trend, {super.key});
  final Logbook book;
  final Trend trend;
  @override
  State<CompareVisits> createState() => _CompareVisitsState();
}

class _CompareVisitsState extends State<CompareVisits> {
  String? left, right;
  @override
  Widget build(BuildContext context) {
    final list = widget.trend.byVisit;
    String key(Trend t) => t.entries.first.visit.id;
    final a = list.where((t) => key(t) == left).firstOrNull ?? list[list.length - 2];
    final b =
        list.where((t) => key(t) == right && key(t) != key(a)).firstOrNull ??
        list.lastWhere((t) => key(t) != key(a));
    final diff = b.differenceFrom(a);
    if (diff == null) return const SizedBox.shrink();
    final sign = diff > 0 ? '+' : '';
    final colors = Theme.of(context).colorScheme;
    Future<void> choose(bool second) async {
      final id = await menu<String>(context, second ? 'Tweede beurt' : 'Eerste beurt', [
        for (final t in list.reversed)
          if (key(t) != key(second ? a : b))
            (
              key(t),
              '${fmtDate(t.entries.first.visit.date, year: true)} · ${t.entries.first.visit.title}\n${plural(t.entries.length)} · ${t.total}/${t.maximum}',
              Icons.calendar_today_outlined,
            ),
      ]);
      if (mounted && id != null) {
        setState(() {
          left = second ? key(a) : id;
          right = second ? id : key(b);
        });
      }
    }

    Widget row(Trend t, bool second) {
      final v = t.entries.first.visit;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: list.length > 2 ? () => choose(second) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${fmtDate(v.date, year: true)} · ${v.title}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (list.length > 2) const Icon(Icons.unfold_more),
                ],
              ),
            ),
          ),
          Semantics(
            label: pct(t.percent),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(
                value: t.percent / 100,
                minHeight: 10,
                color: second
                    ? colors.primary
                    : colors.brightness == Brightness.dark
                    ? const Color(0xff9bc5e4)
                    : const Color(0xff5478a1),
                backgroundColor: colors.surfaceContainerHighest,
              ),
            ),
          ),
          TextButton(
            onPressed: () => showPage(context, CardList(widget.book, t.entries)),
            child: Text(
              '${t.total}/${t.maximum} · ${pct(t.percent)} · ${plural(t.entries.length)}',
            ),
          ),
        ],
      );
    }

    return Panel(
      inset: 6,
      child: ExpansionTile(
        leading: const Icon(Icons.compare_arrows),
        title: const Text('Beurten vergelijken'),
        subtitle: Text('$sign${diff.toStringAsFixed(1).replaceFirst('.', ',')} procentpunt'),
        shape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        children: [
          row(a, false),
          row(b, true),
          const Text(
            'Tweede beurt min eerste beurt. Alleen bevestigde kaarten uit de gekozen groep.',
            style: TextStyle(fontSize: 14),
          ),
          TextButton.icon(
            onPressed: () => setState(() {
              left = key(b);
              right = key(a);
            }),
            icon: const Icon(Icons.swap_vert),
            label: const Text('Omwisselen'),
          ),
        ],
      ),
    );
  }
}

class AttemptList extends StatelessWidget {
  const AttemptList(this.title, this.entries, {super.key, this.pairs, this.book});
  final Logbook? book;
  final String title;
  final List<Entry> entries;
  final List<Comparison>? pairs;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: ListView.builder(
        padding: pad,
        itemCount: entries.length,
        itemBuilder: (context, i) {
          final e = entries[i], pair = pairs?[i];
          Widget row() {
            if (book != null && !identical(book!.data.cards[e.card.id], e.card)) {
              return const SizedBox.shrink();
            }
            return ListTile(
              leading: book == null
                  ? null
                  : Thumbnail(book!, e.card.work.photo, size: 44, turns: e.card.work.turns),
              title: Text('${fmtDate(e.visit.date, year: true)} · ${e.title}'),
              subtitle: Text(
                pair == null ? e.card.label : '${pair.trial.proposal} → ${pair.review.outcome}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showPage(
                context,
                book == null ? ReviewHistory(e.card) : ReviewScreen(book!, e.card),
              ),
            );
          }

          return book == null
              ? row()
              : ListenableBuilder(listenable: book!, builder: (_, _) => row());
        },
      ),
    ),
  );
}
