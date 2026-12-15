import 'common.dart';
import 'spec_fields.dart';
import 'review.dart';
import '../detection/analysis.dart';
import '../detection/paper.dart';

Future<void> reviewQueue(
  BuildContext context,
  Logbook book,
  Visit visit, {
  Sheet? start,
  List<Sheet>? across,
}) async {
  final list = across ?? book.forVisit(visit.id);
  if (list.isEmpty) return;
  final first =
      start ??
      list.where((c) => c.open && !c.deferred).firstOrNull ??
      list.where((c) => c.open).firstOrNull ??
      list.first;
  final index = list.indexOf(first);
  if (index < 0) return;
  final order = [
    ...list.skip(index),
    ...list.take(index),
  ].where((c) => c == first || c.open).toList();
  for (final (step, c) in order.indexed) {
    if (!context.mounted) return;
    if ((!c.open && c != first) || !identical(book.data.cards[c.id], c)) continue;
    final next = await showPage<bool>(
      context,
      ReviewScreen(book, c, step: step + 1, steps: order.length),
    );
    if (next != true) return;
  }
  if (context.mounted && order.length > 1) {
    final left = order.where((c) => c.open && identical(book.data.cards[c.id], c)).length;
    message(
      context,
      left == 0
          ? 'Klaar · ${plural(order.length)} verwerkt.'
          : 'Ronde klaar · ${plural(left)} nog open.',
    );
  }
}

class VisitScreen extends StatefulWidget {
  const VisitScreen(this.book, this.visit, {super.key, this.fresh = false});
  final Logbook book;
  final Visit visit;
  final bool fresh;
  @override
  State<VisitScreen> createState() => _VisitScreenState();
}

class _VisitScreenState extends State<VisitScreen> {
  Visit get v => widget.visit;
  Logbook get book => widget.book;
  bool busy = false;
  late bool expand = widget.fresh;
  void save() {
    book.saveVisit(v);
  }

  Future<void> changeDate() async {
    final result = await showDatePicker(
      context: context,
      initialDate: v.date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (result != null && mounted) {
      v.date = result;
      save();
    }
  }

  int placeVersion = 0;
  bool compact = true;
  Future<void> linkPhoto(Sheet src, List<Sheet> list, Sheet? prior) async {
    final other = list.where((c) => c != src && c.job == null && c.work.photo != null).toList();
    if (other.isEmpty) return;
    if (prior != null && other.remove(prior)) other.insert(0, prior);
    final keep = await showModalBottomSheet<Sheet>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          padding: pad,
          shrinkWrap: true,
          children: [
            Text('Foto van kaart ${list.indexOf(src) + 1} koppelen', style: heading),
            smallGap,
            const Text('Kies de kaart die je wilt behouden. Beide originelen blijven bewaard.'),
            gap,
            for (final c in other)
              ListTile(
                leading: Thumbnail(book, c.work.photo, size: 50),
                title: Text('Kaart ${list.indexOf(c) + 1} · ${c.work.spec.rule.name}'),
                subtitle: Text(c == prior ? 'Kort na elkaar gefotografeerd' : c.label),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (!mounted || keep == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Dezelfde kaart?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Thumbnail(book, keep.work.photo, size: 100),
                Thumbnail(book, src.work.photo, size: 100),
              ],
            ),
            gap,
            Text(
              'Kaart ${list.indexOf(keep) + 1} blijft staan. Alleen de losse foto van kaart ${list.indexOf(src) + 1} wordt als bijlage toegevoegd.',
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Apart houden')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Koppelen')),
        ],
      ),
    );
    if (yes == true && mounted) {
      await protect(context, () async {
        await book.linkAsExtra(src, keep);
        if (mounted) message(context, 'Beide foto’s bij één kaart bewaard.');
      });
    }
  }

  Widget tile(Sheet card, List<Sheet> list, int index, {required bool grid}) {
    final proposal = suggestion(card);
    final linked = possiblePair(card, list, book.data.photos);
    final date = captureTime(book.data.photos[card.work.photo]);
    final warnings = photoWarnings(card);
    final link =
        list.length > 1 && card.untouchedPhoto && card.photos.length == 1 && !card.inspecting;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Kaart ${index + 1}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        Text(
          !card.work.spec.rule.known && proposal != null
              ? 'Voorstel · ${proposal.name}'
              : card.work.spec.title,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 5),
        StatusLine(card),
        if (card.active != null)
          Text(
            '${card.active!.outcome} · ${card.active!.method}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        if (warnings.isNotEmpty && card.active == null)
          Text(
            warnings.first,
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? ochre
                  : const Color(0xff875500),
              fontSize: 13,
            ),
          ),
        if (date != null && !grid)
          Text(
            'Opname · ${fmtDate(date, year: true)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
    return Panel(
      inset: 11,
      tap: () => reviewQueue(context, book, v, start: card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (grid) ...[
            LayoutBuilder(
              builder: (_, box) =>
                  Thumbnail(book, card.work.photo, size: box.maxWidth, turns: card.work.turns),
            ),
            smallGap,
            info,
          ] else
            Row(
              children: [
                Thumbnail(book, card.work.photo, size: 66, turns: card.work.turns),
                const SizedBox(width: 12),
                Expanded(child: info),
                const Icon(Icons.chevron_right),
              ],
            ),
          if (link && linked != null)
            TextButton.icon(
              onPressed: () => linkPhoto(card, list, linked),
              icon: const Icon(Icons.link),
              label: const Text('Zelfde kaart?'),
            )
          else if (link && !grid)
            TextButton.icon(
              onPressed: () => linkPhoto(card, list, null),
              icon: const Icon(Icons.attach_file),
              label: const Text('Als bijlage koppelen'),
            ),
        ],
      ),
    );
  }

  final fieldsKey = GlobalKey();
  Future<void> fillCards(int count) async {
    if (busy) return;
    await protect(context, () async {
      await book.flush();
      if (!mounted ||
          !await confirm(
            context,
            'Lege velden aanvullen?',
            '${plural(count)} krijgen de ontbrekende gegevens van deze beurt. Eigen keuzes, eerdere pogingen en resultaten blijven behouden.',
            'Aanvullen',
          )) {
        return;
      }
      final changed = await book.completeDefaults(v);
      if (mounted) message(context, '${plural(changed.length)} aangevuld.');
      for (final c in changed) {
        await ProcessingQueue.of(book).schedule(c);
      }
      if (mounted) setState(() => expand = false);
    });
  }

  Future<void> showFields() async {
    setState(() => expand = true);
    await WidgetsBinding.instance.endOfFrame;
    if (fieldsKey.currentContext != null) {
      await Scrollable.ensureVisible(
        fieldsKey.currentContext!,
        alignment: 0.02,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> addManual([Revision? repeat]) async {
    if (busy) return;
    busy = true;
    await protect(context, () async {
      await book.flush();
      final c = await book.addManual(v, repeat: repeat);
      if (mounted) await reviewQueue(context, book, v, start: c);
    });
    busy = false;
  }

  Future<void> options() async {
    final action = await menu(context, 'Beurt', [
      (
        'close',
        v.closed ? 'Beurt heropenen' : 'Beurt afsluiten',
        v.closed ? Icons.lock_open : Icons.done_all,
      ),
      ('delete', 'Beurt verwijderen', Icons.delete_outline),
    ]);
    if (!mounted || action == null) return;
    await protect(context, () async {
      final cards = book.forVisit(v.id);
      if (action == 'delete') {
        final photos = {for (final c in cards) ...c.photos}.length;
        if (!await confirm(
          context,
          'Hele beurt verwijderen?',
          'Je verwijdert ${plural(cards.length)} en ${plural(photos, 'gekoppelde foto', 'gekoppelde foto’s')}. Gedeelde originelen blijven behouden.',
          'Verwijderen',
          danger: true,
        )) {
          return;
        }
        await book.delete(v);
        if (mounted) Navigator.pop(context);
      } else {
        if (!v.closed &&
            cards.any((c) => c.open) &&
            !await confirm(
              context,
              'Er zijn open kaarten',
              'De concepten blijven in de historiek beschikbaar.',
              'Toch afsluiten',
            )) {
          return;
        }
        v.closed = !v.closed;
        await book.saveVisit(v);
        await book.flush();
        if (mounted && v.closed) Navigator.pop(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (ctx, _) {
      final list = book.forVisit(v.id);
      final open = list.where((c) => c.open).length;
      final n = list.where((c) => c.active != null).length;
      final fill = list.where((c) => book.completedDefaults(v, c) != null).length;
      final noProfile = list
          .where((c) => c.work.photo != null && c.active == null && !c.work.spec.rule.known)
          .length;
      final last = list.reversed
          .map((e) => e.active)
          .whereType<Revision>()
          .where((r) => r.work.manual)
          .firstOrNull;
      final locations = {
        for (final old in book.visits.toList().reversed)
          if (old.id != v.id && old.place.trim().isNotEmpty) old.place.trim(),
      }.take(4);
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.fresh && list.isEmpty ? 'Nieuwe beurt' : v.title),
          actions: [
            IconButton(
              tooltip: 'Beurt beheren',
              onPressed: options,
              icon: const Icon(Icons.more_vert),
            ),
          ],
        ),
        bottomNavigationBar: list.isEmpty
            ? null
            : ActionBar(
                child: FilledButton.icon(
                  onPressed: () => reviewQueue(context, book, v),
                  icon: Icon(open > 0 ? Icons.fact_check_outlined : Icons.visibility_outlined),
                  label: Text(open > 0 ? '${plural(open)} controleren' : 'Kaarten bekijken'),
                ),
              ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: pad,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (v.closed) ...[
                  Notice(
                    '${fullDate(v.date)} ${v.date.year} · Afgesloten. Je kunt de kaarten blijven nakijken.',
                    label: 'Heropenen',
                    action: () {
                      v.closed = false;
                      save();
                    },
                  ),
                  gap,
                ],
                if (!v.closed) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          list.isEmpty ? 'Kaarten toevoegen' : 'Kaarten verzamelen',
                          style: heading,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Datum kiezen',
                        onPressed: changeDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                      ),
                    ],
                  ),
                  Text(
                    '${fullDate(v.date)} ${v.date.year}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  gap,
                  PhotoActions(
                    book,
                    v,
                    queued: ProcessingQueue.of(book).intake,
                    after: () {
                      if (book.forVisit(v.id).isNotEmpty) setState(() => expand = false);
                    },
                  ),
                  smallGap,
                  TextButton.icon(
                    onPressed: () => addManual(),
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Handmatig invoeren'),
                  ),
                  if (last != null)
                    OutlinedButton.icon(
                      onPressed: () => addManual(last),
                      icon: const Icon(Icons.playlist_add),
                      label: Text('Nog een kaart op ${last.outcome.maximum}'),
                    ),
                  gap,
                  if (list.isNotEmpty && !expand && fill > 0) ...[
                    Notice(
                      'Vul de ontbrekende gegevens van ${plural(fill)} in één keer aan.',
                      action: () => fillCards(fill),
                      label: 'Beurtgegevens toepassen',
                    ),
                    gap,
                  ] else if (!expand && noProfile > 0) ...[
                    Notice(
                      '${plural(noProfile)} zonder kaarttype. Kies het hier voor de hele beurt.',
                      action: showFields,
                      label: 'Kaarttype kiezen',
                    ),
                    gap,
                  ],
                ],
                if (list.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text('${plural(list.length)} · $n bevestigd', style: heading),
                      ),
                      if (list.any((c) => c.work.photo != null))
                        IconButton(
                          tooltip: compact ? 'Lijstweergave' : 'Fotorooster',
                          onPressed: () => setState(() => compact = !compact),
                          icon: Icon(compact ? Icons.view_list_outlined : Icons.grid_view_rounded),
                        ),
                    ],
                  ),
                  smallGap,
                  LayoutBuilder(
                    builder: (ctx, box) {
                      final grid =
                          compact &&
                          list.any((c) => c.work.photo != null) &&
                          MediaQuery.textScalerOf(ctx).scale(1) <= 1.25 &&
                          box.maxWidth >= 300;
                      final columns = !grid
                          ? 1
                          : box.maxWidth > 680
                          ? 4
                          : box.maxWidth > 490
                          ? 3
                          : 2;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final (i, c) in list.indexed)
                            SizedBox(
                              width: (box.maxWidth - (columns - 1) * 10) / columns,
                              child: tile(c, list, i, grid: grid),
                            ),
                        ],
                      );
                    },
                  ),
                  gap,
                ],
                ListTile(
                  key: fieldsKey,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gegevens van de beurt', style: heading),
                  subtitle: expand
                      ? null
                      : Text('${fmtDate(v.date, year: true)} · ${v.defaults.title}'),
                  trailing: Icon(expand ? Icons.expand_less : Icons.expand_more),
                  onTap: () => setState(() => expand = !expand),
                ),
                if (expand) ...[
                  if (list.isNotEmpty) ...[
                    const Text(
                      'Deze keuzes gelden voor nieuwe kaarten. Lege velden op eerdere foto’s kun je hieronder aanvullen.',
                    ),
                    gap,
                  ],
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(fmtDate(v.date, year: true)),
                    leading: const Icon(Icons.event),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: changeDate,
                  ),
                  Field(
                    'Locatie',
                    v.place,
                    (s) {
                      v.place = s;
                      save();
                    },
                    hint: 'Optioneel',
                    icon: Icons.place_outlined,
                    key: ValueKey(placeVersion),
                  ),
                  if (book.prefs['recent'] != false && locations.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final place in locations)
                          ActionChip(
                            label: Text(place, overflow: TextOverflow.ellipsis),
                            onPressed: () {
                              v.place = place;
                              save();
                              setState(() => placeVersion++);
                            },
                          ),
                      ],
                    ),
                  gap,
                  SpecFields(book, v.defaults, save),
                  gap,
                  if (!v.closed && fill > 0) ...[
                    FilledButton.tonalIcon(
                      onPressed: () => fillCards(fill),
                      icon: const Icon(Icons.playlist_add_check),
                      label: Text('Lege velden aanvullen · ${plural(fill)}'),
                    ),
                    gap,
                  ],
                  Field(
                    'Notities',
                    v.notes,
                    (s) {
                      v.notes = s;
                      save();
                    },
                    lines: 3,
                    hint: 'Optioneel',
                  ),
                  gap,
                ],
                SaveStatus(book),
                gap,
                if (list.isNotEmpty && !v.closed)
                  OutlinedButton.icon(
                    onPressed: () => protect(context, () async {
                      if (open > 0 &&
                          !await confirm(
                            context,
                            'Beurt afsluiten?',
                            'Er blijven $open open kaarten in de historiek.',
                            'Afsluiten',
                          )) {
                        return;
                      }
                      v.closed = true;
                      await book.saveVisit(v);
                      await book.flush();
                      if (context.mounted) Navigator.pop(context);
                    }),
                    icon: const Icon(Icons.done_all),
                    label: const Text('Beurt afsluiten'),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
