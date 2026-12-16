import '../common.dart';
import '../../detection/paper.dart';

class ReviewHistory extends StatelessWidget {
  const ReviewHistory(this.card, {super.key});
  final Sheet card;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kaartgeschiedenis')),
    body: ListView(
      padding: pad,
      children: [
        const Text('Bevestigde resultaten', style: heading),
        if (card.active == null) const Text('Nog geen resultaat.'),
        for (final r in card.revisions.reversed)
          ExpansionTile(
            title: Text('${r.outcome} · ${r.method}${r == card.active ? ' · actief' : ''}'),
            subtitle: Text(
              '${fmtDate(DateTime.parse(r.at).toLocal(), year: true)} · ${r.work.spec.title}',
            ),
            children: [
              if (r.work.spec.rule.known) Text(r.work.spec.rule.edition),
              if (!r.work.manual) Text(r.work.spec.scoringLabel),
              if (r.work.manual && r.work.perPoint) Text(r.work.entries.join(' · ')),
              if (!r.work.manual && r.work.partial)
                const Text('Deelfoto · alleen zichtbare markeringen'),
              if (r.work.note.isNotEmpty) Text(r.work.note),
              for (final e in r.work.log)
                ListTile(title: Text(e['action']), subtitle: Text(e['at'])),
            ],
          ),
        gap,
        const Text('Fotopogingen', style: heading),
        for (final (i, check) in card.printChecks.indexed)
          ListTile(
            title: Text('${i + 1} · ${printRule(check)?.name ?? 'Drukwerk onbekend'}'),
            subtitle: Text(
              ['Fotocontrole', '${(check['turns'] ?? 0) * 90}°', ...printFlags(check)].join(' · '),
            ),
          ),
        if (card.attempts.isEmpty) const Text('Geen scorevoorstellen op basis van de foto.'),
        for (final (i, t) in card.attempts.indexed)
          ExpansionTile(
            title: Text('Poging ${i + 1} · ${t.proposal ?? 'geen volledige score'}'),
            subtitle: Text('${t.engine} · ${t.elapsed} ms\n${t.issues.join(' · ')}'),
            children: [
              if (t.failure != null) Text(t.failure!),
              Text(t.spec.title),
              if (t.previous != null)
                ExpansionTile(
                  title: Text(
                    '${(t.previous!['marks'] as List).length} eerdere markeringen bewaard',
                  ),
                  children: [
                    for (final m in rows(t.previous!['marks'], Mark.read))
                      ListTile(
                        title: Text(
                          m.miss
                              ? 'Misser'
                              : '${m.count}× · ${m.x.toStringAsFixed(1)} / ${m.y.toStringAsFixed(1)} mm',
                        ),
                        subtitle: Text(
                          [
                            m.source,
                            m.reason,
                            if (m.choice == Choice.excluded) 'Uitgesloten',
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                      ),
                  ],
                ),
              for (final e in t.marks.indexed)
                ListTile(
                  title: Text(
                    '${e.$2.caption(t.spec.rule, e.$1)} · ${e.$2.reason.isEmpty ? 'Voorstel' : e.$2.reason}',
                  ),
                  subtitle: Text('${e.$2.x.toStringAsFixed(1)} / ${e.$2.y.toStringAsFixed(1)} mm'),
                ),
            ],
          ),
      ],
    ),
  );
}
