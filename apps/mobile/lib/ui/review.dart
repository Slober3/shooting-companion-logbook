import 'dart:io';

import 'common.dart';
import 'spec_fields.dart';
import 'board.dart';
import '../domain/scoring.dart';
import '../detection/analysis.dart';
import '../detection/paper.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen(this.book, this.card, {super.key, this.step = 1, this.steps = 1});
  final Logbook book;
  final Sheet card;
  final int step, steps;
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  Sheet get c => widget.card;
  Logbook get book => widget.book;
  Work get w => c.work;
  bool busy = false;
  int reset = 0;
  final board = GlobalKey<BoardState>();
  final undo = <Work>[];
  final scroll = ScrollController();
  String? selectedBull, fileKey;
  Future<File>? image;
  void save() {
    book.save(c);
    setState(() {});
  }

  void remember() {
    if (undo.length == 30) undo.removeAt(0);
    undo.add(w.copy());
  }

  void rollback() {
    if (undo.isEmpty) return;
    c.work = undo.removeLast();
    reset++;
    save();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> finish() async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = true);
    await protect(context, () async {
      await book.flush();
      if (c.dirty || c.active == null) await book.confirmCard(c, generation: c.generation);
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> later() async {
    c.deferred = true;
    await book.save(c, edited: false);
    if (mounted && book.error == null) Navigator.pop(context, true);
  }

  Future<void> actions() async {
    final choice = await menu<String>(context, 'Kaart beheren', [
      if (c.active != null && c.dirty) ('undo', 'Wijzigingen annuleren', Icons.undo),
      if (c.revisions.isNotEmpty || c.attempts.isNotEmpty)
        ('versions', 'Pogingen en resultaten', Icons.history),
      if (w.photo != null) ('uncertain', 'Foto onbeslist laten', Icons.help_outline),
      if (w.photo != null) ('blocked', 'Foto niet scorebaar', Icons.hide_image_outlined),
      ('delete', 'Kaart verwijderen', Icons.delete_outline),
    ]);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'undo':
        c.discard();
        undo.clear();
        await book.save(c, edited: false);
        if (mounted) setState(() => reset++);
      case 'versions':
        await showPage(context, ReviewHistory(c));
      case 'uncertain':
        remember();
        w.status = PhotoState.uncertain;
        w.record('onbeslist');
        save();
      case 'blocked':
        remember();
        w.status = PhotoState.blocked;
        w.record('niet scorebaar');
        save();
      case 'delete':
        if (!await confirm(
          context,
          'Kaart verwijderen?',
          'De kaart heeft ${c.photos.length} gekoppelde foto’s en ${c.revisions.length} resultaatversies.',
          'Verwijderen',
          danger: true,
        )) {
          return;
        }
        await book.delete(book.data.visits[c.visit]!, only: c);
        if (mounted) Navigator.pop(context);
    }
  }

  Future<void> scan() async {
    if (c.job != null || c.inspecting || c.filed) return;
    if (!book.experimental) {
      if (!await confirm(
        context,
        'Proefstand inschakelen?',
        'Alle fotovoorstellen zijn experimenteel. Controleer het kaarttype, de uitlijning en de markeringen. Iedere score is indicatief. De keuze geldt ook voor nieuwe foto’s op dit toestel.',
        'Inschakelen',
      )) {
        return;
      }
      await book.setPref('experimental', true);
    }
    if (!mounted) return;
    if (w.marks.isNotEmpty &&
        !await confirm(
          context,
          'Nieuwe analyse starten?',
          'Een geslaagde poging vervangt de huidige markeringen. Vorige beoordelingen blijven in de historie.',
          'Opnieuw analyseren',
        )) {
      return;
    }
    if (!mounted) return;
    remember();
    await ProcessingQueue.of(book).schedule(c);
  }

  Future<void> rotate(int direction) async {
    if (w.photo == null || c.job != null || c.inspecting) return;
    if ((w.marks.isNotEmpty || w.anchor != null) &&
        !await confirm(
          context,
          'Foto draaien?',
          'De huidige uitlijning en posities worden losgekoppeld. Eerdere pogingen, resultaten en het origineel blijven behouden.',
          'Draaien',
        )) {
      return;
    }
    if (!mounted) return;
    remember();
    selectedBull = null;
    w.rotate(direction);
    save();
    if (c.paperInfo == null) await ProcessingQueue.of(book).intake(c);
  }

  Future<void> filePhoto() async {
    if (busy) return;
    final closing = !c.filed;
    await book.filePhoto(c, filed: closing);
    if (mounted && closing) {
      message(context, 'Alleen als foto bewaard. Je kunt later een score toevoegen in Historiek.');
      Navigator.pop(context, true);
    }
  }

  Future<void> align() async {
    final file = await PhotoStore(book).prepare(w.photo!, turns: w.turns);
    if (!mounted) return;
    final value = await showPage<Json>(context, AlignmentScreen(file, w));
    if (value == null || !mounted) return;
    final updated = w.copy();
    alignWork(updated, value);
    remember();
    c.work = updated;
    save();
  }

  Future<bool> resetProfile() async {
    if ((w.marks.isNotEmpty || w.anchor != null) &&
        !await confirm(
          context,
          'Ander profiel kiezen?',
          'De huidige uitlijning en markeringen horen bij het vorige profiel. Bevestigde resultaten blijven behouden.',
          'Profiel wijzigen',
        )) {
      return false;
    }
    remember();
    w.resetPositions();
    selectedBull = null;
    return true;
  }

  void edit(Mark m, bool add) {
    remember();
    if (add) {
      w.marks.add(m);
    } else {
      w.marks[w.marks.indexWhere((e) => e.id == m.id)] = m;
    }
    // The operator has supplied a new location. Drop the uncertainty from
    // the old proposal and apply the normal manual review threshold.
    m.uncertaintyMm = null;
    m.choice = Choice.proposed;
    if (boundaries(w).contains(m.id)) {
      m.choice = Choice.pending;
      m.reason = 'Scoregrens';
    } else {
      m.choice = Choice.checked;
      m.reason = '';
    }
    w.record(add ? 'toegevoegd' : 'verplaatst', m);
    w.refresh();
    save();
  }

  void miss([String? bull]) {
    remember();
    final m = Mark(miss: true, bull: bull);
    w.marks.add(m);
    w.record('misser', m);
    w.refresh();
    save();
  }

  Future<void> inspect(Mark m) async {
    final caption = m.caption(w.spec.rule, w.marks.indexOf(m));
    if (!m.miss) {
      board.currentState?.focus(m.x, m.y, id: m.id, zoom: w.spec.rule.isBr ? 9 : 10);
      if (scroll.hasClients && scroll.offset > 0) {
        await scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
        if (!mounted) return;
      }
    }
    final choice = await menu(context, '$caption${m.reason.isEmpty ? '' : ' · ${m.reason}'}', [
      if (!m.miss && m.reason != 'Proefroos') ...[
        ('yes', 'Eén markering bevestigen', Icons.check_circle_outline),
        ('count', 'Meervoudig bevestigen', Icons.filter_2_outlined),
        ('move', 'Verplaatsen', Icons.open_with),
        ('doubt', 'Onbeslist laten', Icons.help_outline),
      ],
      ('no', m.source == 'OpenCV' ? 'Uitsluiten' : 'Verwijderen', Icons.delete_outline),
    ]);
    if (!mounted || choice == null || !w.marks.contains(m)) return;
    if (choice == 'move') {
      board.currentState?.relocate(m);
      scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      return;
    }
    int count = 1;
    if (choice == 'count') {
      final answer = await askText(
        context,
        'Aantal op deze positie',
        number: true,
        initial: m.count > 1 ? m.count.toString() : '',
        hint: 'Vul alleen een zeker aantal in. Kies anders Onbeslist.',
      );
      if (!mounted || answer == null) return;
      count = int.tryParse(answer) ?? 0;
      if (count < 2 || count > 1000) {
        message(context, 'Vul een geheel aantal van 2 t/m 1000 in.');
        return;
      }
    }
    if (w.spec.rule.isBr &&
        (choice == 'yes' || choice == 'count') &&
        w.spec.rule.target!.bullAt(m.x, m.y, recordOnly: true) == null) {
      message(context, 'Controleer eerst de positie binnen een wedstrijdvak.');
      return;
    }
    remember();
    if (choice == 'no') {
      m.choice = Choice.excluded;
      if (m.source != 'OpenCV') w.marks.remove(m);
      w.record('verwijderd', m);
    } else if (choice == 'doubt') {
      m.choice = Choice.pending;
      m.reason = m.reason.isEmpty ? 'Onbeslist' : m.reason;
      w.record('onbeslist', m);
    } else {
      m.choice = Choice.checked;
      m.count = count;
      w.record('bevestigd', m);
    }
    w.refresh();
    save();
  }

  void changeMode() {
    remember();
    w.manual = !w.manual;
    if (!w.manual && w.status == PhotoState.attachment) w.status = PhotoState.waiting;
    if (!w.manual && w.status == PhotoState.uncertain && w.pending.isEmpty && w.aligned) {
      w.refresh();
    }
    reset++;
    save();
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Widget manual() => Column(
    key: ValueKey(reset),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Bekend resultaat', style: heading),
      gap,
      Pair(
        Field('Score', w.total, (v) {
          w.total = v;
          save();
        }, number: true),
        Field(
          'Maximum',
          w.spec.rule.isBr ? '250' : w.maximum,
          (v) {
            w.maximum = v;
            save();
          },
          number: true,
          enabled: !w.spec.rule.isBr,
          key: ValueKey(w.spec.rule.isBr),
        ),
        breakAt: 238,
      ),
      gap,
      Pair(
        Field(
          'Aantal',
          w.count,
          (v) {
            w.count = v;
            save();
          },
          number: true,
          hint: 'Optioneel',
        ),
        Field(
          'X-count',
          w.x,
          (v) {
            w.x = v;
            save();
          },
          number: true,
          hint: 'Optioneel',
        ),
        breakAt: 238,
      ),
      if (w.photo != null) ...[
        smallGap,
        if (w.anchor == null &&
            w.trial == null &&
            w.marks.isEmpty &&
            (w.status == PhotoState.waiting || w.status == PhotoState.attachment))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Foto alleen als bijlage'),
            subtitle: const Text(
              'Na bevestiging verdwijnt deze kaart uit de wachtrij. De foto blijft in Historiek.',
            ),
            value: w.status == PhotoState.attachment,
            onChanged: (value) {
              remember();
              w.status = value ? PhotoState.attachment : PhotoState.waiting;
              w.record(value ? 'foto als bijlage' : 'foto controleren');
              save();
            },
          )
        else
          const Notice(
            'Dit resultaat telt één keer mee. De beoordeling van de foto blijft apart bewaard.',
          ),
      ],
    ],
  );
  Widget bullGrid() {
    final empty = w.emptyBulls;
    final bulls = w.spec.rule.target!.recordBulls;
    final chosen = bulls.where((b) => b.id == selectedBull).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${25 - empty.length}/25 vakken ingevuld', style: heading),
        smallGap,
        const Text(
          'Laagste score per vak · geen strafpunten. Proefroosjes tellen niet mee.',
          style: TextStyle(fontSize: 14),
        ),
        smallGap,
        LayoutBuilder(
          builder: (ctx, box) => Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final b in bulls)
                Builder(
                  builder: (ctx) {
                    final list = w.marks.where(
                      (m) => m.bull == b.id && m.choice != Choice.excluded,
                    );
                    final flag = list.any((m) => m.choice == Choice.pending)
                        ? '?'
                        : empty.contains(b.id)
                        ? '○'
                        : list.fold(0, (n, m) => n + m.count) > 1
                        ? '×'
                        : '✓';
                    return SizedBox(
                      width: (box.maxWidth - 16) / 5,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: b.id == selectedBull
                              ? Theme.of(ctx).colorScheme.primaryContainer
                              : null,
                        ),
                        onPressed: () {
                          setState(() => selectedBull = b.id);
                          board.currentState?.focus(b.centerXMm, b.centerYMm, zoom: 6);
                          scroll.animateTo(
                            0,
                            duration: const Duration(milliseconds: 230),
                            curve: Curves.easeOut,
                          );
                        },
                        child: Text('${b.label} $flag', textAlign: TextAlign.center),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const Text(
          '○ open    ✓ gekozen    ? twijfel    × meerdere',
          style: TextStyle(fontSize: 13),
        ),
        if (chosen != null) ...[
          smallGap,
          OutlinedButton.icon(
            onPressed: () => miss(chosen.id),
            icon: const Icon(Icons.remove_circle_outline),
            label: Text('Misser in vak ${chosen.label}'),
          ),
        ],
      ],
    );
  }

  Widget photoArea() {
    final can = w.spec.measurable;
    final key = '${w.photo}.${w.turns}';
    if (fileKey != key) {
      fileKey = key;
      image = w.photo == null ? null : PhotoStore(book).prepare(w.photo!, turns: w.turns);
    }
    final last = c.attempts
        .where(
          (t) =>
              t.photo == w.photo &&
              (t.evidence['turns'] ?? 0) == w.turns &&
              t.spec.rule.version == w.spec.rule.version,
        )
        .lastOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (w.photo != null || can && !w.manual)
          FutureBuilder<File>(
            key: ValueKey(fileKey),
            future: image,
            builder: (ctx, snap) {
              if (w.photo != null && !snap.hasData) {
                return snap.hasError
                    ? const Notice(
                        'Foto ontbreekt of is beschadigd. Kies een andere foto of voer zelf een score in.',
                        warn: true,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(child: Thumbnail(book, w.photo, size: 245, turns: w.turns)),
                          smallGap,
                          const LinearProgressIndicator(semanticsLabel: 'Foto openen'),
                        ],
                      );
              }
              if (!w.manual && can && w.aligned && w.status != PhotoState.blocked) {
                return Board(w, snap.data, edit, inspect, key: board);
              }
              if (snap.data == null) return const SizedBox.shrink();
              return ClipRRect(
                borderRadius: cardRadius,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: InteractiveViewer(
                    maxScale: 12,
                    child: Image.file(
                      snap.data!,
                      cacheWidth: 1600,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Notice(
                        'Werkfoto niet leesbaar. Controleer het origineel.',
                        warn: true,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        if (w.photo != null && c.job == null && !c.inspecting)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Links draaien',
                onPressed: () => protect(context, () => rotate(-1)),
                icon: const Icon(Icons.rotate_left),
              ),
              Text(
                w.turns == 0 ? 'Draaien' : '${w.turns * 90}°',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              IconButton(
                tooltip: 'Rechts draaien',
                onPressed: () => protect(context, () => rotate(1)),
                icon: const Icon(Icons.rotate_right),
              ),
            ],
          ),
        if (c.job != null) ...[
          gap,
          const LinearProgressIndicator(),
          smallGap,
          const Text('Bezig met fotocontrole…'),
          TextButton(
            onPressed: () {
              w.record('analyse onderbroken');
              save();
            },
            child: const Text('Handmatig verder'),
          ),
        ],
        if (!w.manual && c.job == null && !c.filed) ...[
          if (!can && w.photo == null) ...[
            gap,
            const Notice(
              'Kies een ingebouwde kaart en een ondersteund scoreprofiel voor posities. Je kunt altijd een bekende score invoeren.',
            ),
          ],
          if (last != null && last.issues.isNotEmpty) ...[
            smallGap,
            Notice(
              [if (last.failure != null) last.failure!, ...last.issues].join(' · '),
              warn: true,
            ),
          ],
          if (w.photo != null && can) ...[
            if (!w.aligned || w.status == PhotoState.blocked) ...[
              gap,
              const Notice(
                'Controleer kaarttype en schaal. Zonder uitlijning is er geen berekende score.',
                warn: true,
              ),
            ],
            smallGap,
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: c.inspecting ? null : () => protect(context, scan),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(last == null ? 'Foto analyseren · proef' : 'Opnieuw analyseren'),
                ),
                TextButton.icon(
                  onPressed: () => protect(context, align),
                  icon: const Icon(Icons.crop_free),
                  label: const Text('Uitlijnen'),
                ),
              ],
            ),
          ],
          if (w.aligned && can && w.status != PhotoState.blocked) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${w.accepted.fold(0, (n, m) => n + m.count)} gekozen · ${w.pending.length} open',
                  ),
                ),
                if (!w.spec.rule.isBr)
                  TextButton.icon(
                    onPressed: () => miss(),
                    icon: const Icon(Icons.remove_circle_outline),
                    label: const Text('Misser'),
                  ),
              ],
            ),
            if (w.spec.rule.isBr) ...[smallGap, bullGrid(), gap],
            if (last != null && w.marks.isEmpty)
              const Notice('Geen voorstellen gevonden. Voeg zelf een punt toe of bewaar de foto.'),
            if (w.pending.isNotEmpty)
              const Notice(
                'Controleer de gemarkeerde twijfelgevallen. Een onzichtbare overlap mag onbeslist blijven.',
                warn: true,
              ),
            if (w.status == PhotoState.uncertain && w.pending.isEmpty)
              Notice(
                'De foto is onbeslist.',
                action: () {
                  remember();
                  w.refresh();
                  save();
                },
                label: 'Controle hervatten',
              ),
            ...markList(),
          ],
        ],
      ],
    );
  }

  List<Widget> markList() {
    final values = {for (final s in details(w)?.shots ?? const <ScoredImpact>[]) s.impact.id: s};
    return [
      for (final (i, m) in w.marks.indexed)
        if (m.reason != 'Proefroos')
          ListTile(
            key: ValueKey(m.id),
            contentPadding: EdgeInsets.zero,
            onTap: () => inspect(m),
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: m.choice == Choice.pending ? ochre : mint,
              foregroundColor: ink,
              child: Text(
                m.badge(w.spec.rule, i),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            title: Text(
              m.miss
                  ? 'Misser'
                  : switch (m.choice) {
                      Choice.pending => m.reason.isEmpty ? 'Twijfel' : m.reason,
                      Choice.excluded => 'Uitgesloten',
                      Choice.proposed => 'Voorstel',
                      Choice.checked => 'Nagekeken',
                    },
            ),
            subtitle: w.spec.rule.isBr ? Text(m.caption(w.spec.rule, i)) : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.accepted)
                  Text('${m.count > 1 ? '${m.count} × ' : ''}${values[m.id]?.value ?? '–'}'),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
    ];
  }

  Widget attachments() => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text('Foto’s (${c.photos.length})'),
    children: [
      for (final hash in c.photos)
        ListTile(
          leading: Thumbnail(book, hash, size: 46),
          title: Text(
            hash == w.photo
                ? 'Scorefoto'
                : hash == w.reference
                ? 'Referentiefoto'
                : 'Eerdere foto',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => protect(context, () async {
            final file = await PhotoStore(book).prepare(hash);
            if (!mounted) return;
            final make = await showPage<bool>(
              context,
              Scaffold(
                appBar: AppBar(title: const Text('Foto bekijken')),
                body: Center(
                  child: InteractiveViewer(maxScale: 15, child: Image.file(file, cacheWidth: 1800)),
                ),
                bottomNavigationBar: hash == w.photo
                    ? null
                    : ActionBar(
                        child: Builder(
                          builder: (ctx) => FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Als scorefoto gebruiken'),
                          ),
                        ),
                      ),
              ),
            );
            if (make == true &&
                mounted &&
                await confirm(
                  context,
                  'Scorefoto vervangen?',
                  'De huidige markeringen worden losgekoppeld. De vorige foto blijft bewaard.',
                  'Vervangen',
                )) {
              remember();
              w.setPhoto(hash);
              save();
              if (c.paperInfo == null) await ProcessingQueue.of(book).intake(c);
            }
          }),
        ),
      if (c.job == null) ...[
        gap,
        Text(
          w.photo == null ? 'Scorefoto toevoegen' : 'Andere scorefoto toevoegen',
          style: heading,
        ),
        smallGap,
        PhotoActions(
          book,
          book.data.visits[c.visit]!,
          sheet: c,
          queued: ProcessingQueue.of(book).intake,
          after: () {
            setState(() => reset++);
          },
        ),
        gap,
        const Text('Referentiefoto toevoegen', style: heading),
        smallGap,
        PhotoActions(book, book.data.visits[c.visit]!, sheet: c, reference: true),
        gap,
      ],
    ],
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (ctx, _) {
      final list = book.forVisit(c.visit);
      final warning = expectedWarning(w);
      final estimate = w.manual ? null : calculateScore(w);
      final value = w.manual
          ? '${w.total.isEmpty ? '–' : w.total}/${w.spec.rule.isBr
                ? '250'
                : w.maximum.isEmpty
                ? '–'
                : w.maximum}'
          : estimate?.toString() ?? '–';
      final canConfirm = w.manual || estimate != null && boundaries(w).isEmpty;
      final question = w.manual ? null : w.pending.firstOrNull;
      final inProgress = c.job != null;
      final hasNext = widget.step < widget.steps;
      final hint = suggestion(c), warnings = photoWarnings(c);
      final visit = book.data.visits[c.visit];
      if (visit == null || !list.contains(c)) return const SizedBox.shrink();
      final canFile =
          w.photo != null &&
          !inProgress &&
          c.active == null &&
          !w.manual &&
          w.marks.isEmpty &&
          w.total.isEmpty &&
          w.status != PhotoState.uncertain;
      return Scaffold(
        appBar: AppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kaart ${list.indexOf(c) + 1} van ${list.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
                ),
                Text(fmtDate(visit.date, year: true), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Ongedaan maken',
              onPressed: undo.isEmpty || inProgress ? null : rollback,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Kaart beheren',
              onPressed: () => protect(context, actions),
              icon: const Icon(Icons.more_vert),
            ),
          ],
          bottom: widget.steps > 1
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(
                    value: widget.step / widget.steps,
                    semanticsLabel: 'Controle ${widget.step} van ${widget.steps}',
                    minHeight: 4,
                  ),
                )
              : null,
        ),
        bottomNavigationBar: ActionBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.filed)
                FilledButton(
                  onPressed: () => protect(context, filePhoto),
                  child: const Text('Opnieuw controleren'),
                )
              else if (!inProgress && question != null)
                FilledButton(
                  onPressed: () {
                    scroll.animateTo(
                      0,
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOut,
                    );
                    inspect(question);
                  },
                  child: const Text('Bekijk volgende twijfel'),
                )
              else if (!inProgress && canConfirm)
                FilledButton(
                  onPressed: busy ? null : finish,
                  child: Text(
                    !c.dirty && c.active != null
                        ? (hasNext ? 'Volgende kaart' : 'Gereed')
                        : (hasNext ? 'Bevestigen & volgende' : 'Bevestigen'),
                  ),
                )
              else if (!inProgress)
                FilledButton(onPressed: changeMode, child: const Text('Handmatig resultaat')),
              if (MediaQuery.viewInsetsOf(context).bottom == 0 && !c.filed)
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  children: [
                    if (canFile)
                      TextButton(
                        onPressed: () => protect(context, filePhoto),
                        child: const Text('Alleen foto bewaren'),
                      ),
                    TextButton(onPressed: busy ? null : later, child: const Text('Later bekijken')),
                  ],
                ),
            ],
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            controller: scroll,
            padding: pad,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.steps > 1) ...[
                  Text(
                    'Controle ${widget.step} van ${widget.steps}',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: Theme.of(context).colorScheme.primary),
                  ),
                  smallGap,
                ],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusLine(c),
                        Text(
                          w.spec.rule.known
                              ? w.spec.title
                              : w.spec.measure == Spec.mixed
                              ? Spec.mixed
                              : 'Kaarttype nog open',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    if (value != '–')
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(value, style: scoreStyle),
                          if (!w.manual && estimate != null)
                            Text(
                              'Indicatieve score · ${estimate.x} X',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                  ],
                ),
                if (c.active != null && c.dirty)
                  Text('Vorig resultaat · ${c.active!.outcome} blijft bewaard'),
                if (warning != null) ...[gap, Notice(warning, warn: true)],
                gap,
                if (w.manual) ...[manual(), gap],
                photoArea(),
                if (c.inspecting) ...[
                  smallGap,
                  const LinearProgressIndicator(),
                  const Text('Papier en fotokwaliteit controleren…'),
                ],
                if (w.photo != null &&
                    hint != null &&
                    hint != w.spec.rule &&
                    !inProgress &&
                    !c.filed) ...[
                  smallGap,
                  Notice(
                    'Het drukwerk lijkt op ${hint.name}. Het scoreprofiel blijft apart.',
                    label: '${hint.name} kiezen',
                    action: () async {
                      if (!await resetProfile() || !mounted) return;
                      w.spec.rule = hint;
                      save();
                      setState(() => reset++);
                    },
                  ),
                ],
                if (warnings.isNotEmpty && w.photo != null) ...[
                  smallGap,
                  Notice(warnings.join(' · '), warn: true),
                ],
                if (w.photo != null && !c.inspecting && !inProgress && c.paperInfo == null)
                  TextButton.icon(
                    icon: const Icon(Icons.image_search),
                    label: const Text('Controleer foto en kaarttype'),
                    onPressed: () => protect(context, () => ProcessingQueue.of(book).intake(c)),
                  ),
                if (!inProgress && (w.manual || canConfirm || question != null))
                  OutlinedButton.icon(
                    onPressed: changeMode,
                    icon: Icon(w.manual ? Icons.location_on_outlined : Icons.edit_note),
                    label: Text(
                      w.manual
                          ? (w.photo == null ? 'Posities aanduiden' : 'Foto controleren')
                          : 'Handmatig resultaat',
                    ),
                  ),
                if (!inProgress && !c.filed)
                  ExpansionTile(
                    key: ValueKey('spec$reset'),
                    tilePadding: EdgeInsets.zero,
                    initiallyExpanded: !w.manual && !w.spec.measurable,
                    title: const Text('Kaart en scoreprofiel'),
                    subtitle: Text(w.spec.title),
                    children: [SpecFields(book, w.spec, save, onReset: resetProfile)],
                  ),
                attachments(),
                if (c.attempts.isNotEmpty || c.revisions.isNotEmpty || c.printChecks.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pogingen en resultaten'),
                    leading: const Icon(Icons.history),
                    onTap: () => showPage(context, ReviewHistory(c)),
                  ),
                gap,
                Field(
                  'Notitie bij kaart',
                  w.note,
                  (v) {
                    w.note = v;
                    save();
                  },
                  lines: 2,
                  key: ValueKey('note$reset'),
                ),
                gap,
                SaveStatus(book),
              ],
            ),
          ),
        ),
      );
    },
  );
}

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
              Text(r.work.spec.rule.edition),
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
