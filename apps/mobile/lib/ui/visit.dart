import 'common.dart';
import 'journal/quick_add.dart';
import 'journal/visit_actions.dart';
import 'journal/visit_time.dart';
import 'spec_fields.dart';
import 'review.dart';
import '../detection/analysis.dart';
import '../detection/paper.dart';

/// Keep saved checks and decisions, including those from previous versions,
/// without surfacing automatic labels after the user has opted out.
String journalStatus(Logbook book, Sheet card) {
  if (book.photoAnalysisEnabled || card.work.photo == null || card.filed) return card.label;
  if (card.active != null && !card.open) return 'Bevestigd';
  return card.dirty && card.active != null ? 'Wijziging' : 'Open';
}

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
  bool expand = false;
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
    if (result == null || !mounted || DateUtils.isSameDay(v.date, result)) return;
    if (v.startedAt != null &&
        (v.closed || book.forVisit(v.id).isNotEmpty) &&
        !await confirm(
          context,
          'Datum wijzigen?',
          'De tijden en onderbrekingen vervallen bij een andere datum. Je kunt ze daarna opnieuw invullen.',
          'Datum wijzigen',
        )) {
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    v.changeDate(result);
    save();
  }

  int placeVersion = 0;
  bool compact = true;
  Future<void> linkPhoto(Sheet src, List<Sheet> list, Sheet? prior) async {
    final other = list
        .where((c) => c != src && c.job == null && !c.inspecting && c.work.photo != null)
        .toList();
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
                leading: Thumbnail(book, c.work.photo, size: 50, turns: c.work.turns),
                title: Text('Kaart ${list.indexOf(c) + 1} · ${c.work.spec.rule.name}'),
                subtitle: Text(
                  c == prior ? 'Kort na elkaar gefotografeerd' : journalStatus(book, c),
                ),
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
                Thumbnail(book, keep.work.photo, size: 100, turns: keep.work.turns),
                Thumbnail(book, src.work.photo, size: 100, turns: src.work.turns),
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
    final checks = book.photoAnalysisEnabled;
    final proposal = checks ? suggestion(card) : null;
    final linked = checks ? possiblePair(card, list, book.data.photos) : null;
    final date = captureTime(book.data.photos[card.work.photo]);
    final warnings = checks ? photoWarnings(card) : const <String>[];
    final link =
        list.length > 1 &&
        card.untouchedPhoto &&
        card.photos.length == 1 &&
        !card.inspecting &&
        list.any((c) => c != card && !c.inspecting && c.work.photo != null);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Kaart ${index + 1}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        if (card.work.spec.rule.known || proposal != null || card.work.spec.meters != null)
          Text(
            !card.work.spec.rule.known && proposal != null
                ? 'Voorstel · ${proposal.name}'
                : !card.work.spec.rule.known
                ? '${formatNumber(card.work.spec.meters!)} m'
                : card.work.spec.title,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const SizedBox(height: 5),
        if (checks || card.work.photo == null)
          StatusLine(card)
        else
          Text(
            journalStatus(book, card),
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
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
      tap: () => showPage<bool>(context, ReviewScreen(book, card)),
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

  Future<void> fillCards(int count) async {
    if (busy) return;
    busy = true;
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
      if (book.photoAnalysisEnabled) {
        for (final c in changed) {
          await ProcessingQueue.of(book).schedule(c);
        }
      }
      if (mounted) setState(() => expand = false);
    });
    busy = false;
  }

  Future<void> repeat(Revision previous) async {
    if (busy) return;
    busy = true;
    await protect(
      context,
      () => withVisit(book, v, (visit) async {
        if (mounted) await enterCard(context, book, visit, manual: true, repeat: previous);
      }),
    );
    busy = false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (ctx, _) {
      final list = book.forVisit(v.id);
      final open = list.where((c) => c.open).length;
      final n = list.where((c) => c.active != null).length;
      final fill = list.where((c) => book.completedDefaults(v, c) != null).length;
      final last = list.reversed
          .map((e) => e.active)
          .whereType<Revision>()
          .where((r) => r.work.manual && !r.work.perPoint && r.outcome.maximum != null)
          .firstOrNull;
      final locations = {
        for (final old in book.visits.toList().reversed)
          if (old.id != v.id && old.place.trim().isNotEmpty) old.place.trim(),
      }.take(4);
      return Scaffold(
        appBar: AppBar(
          title: Text(
            widget.fresh && list.isEmpty ? 'Nieuwe beurt' : v.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Beurt verwijderen',
              onPressed: () => removeVisit(context, book, v, popPage: true),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        bottomNavigationBar: open == 0
            ? null
            : ActionBar(
                child: FilledButton.icon(
                  onPressed: () => reviewQueue(context, book, v),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text('${plural(open)} nakijken'),
                ),
              ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: pad,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: changeDate,
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(fmtDate(v.date, year: true)),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                    CloseVisitButton(book, v),
                  ],
                ),
                if (!v.closed) ...[smallGap, QuickAdd(book, v)],
                VisitTime(book, v),
                if (book.error != null) ...[smallGap, SaveStatus(book)],
                smallGap,
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(expand ? 'Beurtgegevens' : 'Gegevens en notities'),
                  subtitle: !expand && v.defaults.rule.known ? Text(v.defaults.title) : null,
                  trailing: Icon(expand ? Icons.expand_less : Icons.expand_more),
                  onTap: () => setState(() => expand = !expand),
                ),
                if (expand) ...[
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
                if (!v.closed && fill > 0 && !expand)
                  TextButton.icon(
                    onPressed: () => fillCards(fill),
                    icon: const Icon(Icons.playlist_add_check),
                    label: Text('Gegevens toepassen op ${plural(fill)}'),
                  ),
                if (!v.closed && !expand && last != null)
                  TextButton.icon(
                    onPressed: () => repeat(last),
                    icon: const Icon(Icons.playlist_add),
                    label: Text('Zelfde invoer op ${last.outcome.maximum}'),
                  ),
                if (list.isEmpty && !expand)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      v.closed
                          ? 'Geen kaarten'
                          : 'Voeg een kaart toe. Alle andere gegevens zijn optioneel.',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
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
              ],
            ),
          ),
        ),
      );
    },
  );
}
