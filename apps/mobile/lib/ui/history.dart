import 'common.dart';
import 'home.dart';
import 'visit.dart';
import '../reporting/reports.dart';

class Filters extends StatelessWidget {
  const Filters(this.selection, this.filter, this.refresh, {super.key, this.search = true});
  final History selection;
  final Filter filter;
  final VoidCallback refresh;
  final bool search;
  Future<void> period(BuildContext context) async {
    final choice = await menu(context, 'Periode', [
      (30, 'Laatste 30 dagen', Icons.today_outlined),
      (90, 'Laatste 90 dagen', Icons.event_note_outlined),
      (365, 'Laatste 365 dagen', Icons.calendar_month_outlined),
      (-1, 'Kies begin- en einddatum', Icons.date_range_outlined),
      (0, 'Alle datums', Icons.all_inclusive),
    ]);
    if (choice == null || !context.mounted) return;
    if (choice == -1) {
      final dates = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
        initialDateRange: filter.from != null && filter.until != null
            ? DateTimeRange(start: filter.from!, end: filter.until!)
            : null,
      );
      if (dates == null || !context.mounted) return;
      filter.from = dates.start;
      filter.until = dates.end;
    } else if (choice > 0) {
      final n = DateTime.now();
      filter.from = DateTime(n.year, n.month, n.day - choice + 1);
      filter.until = DateTime(n.year, n.month, n.day);
    } else {
      filter.from = null;
      filter.until = null;
    }
    refresh();
  }

  Future<void> facet(BuildContext context, Facet f) async {
    final options = selection.options[f]!.toList()..sort();
    final selected = await menu<int>(context, f.title, [
      (-1, 'Alles', Icons.all_inclusive),
      for (final (i, value) in options.indexed)
        (
          i,
          value.isEmpty ? 'Onbekend' : value,
          filter.values[f] == value ? Icons.check_circle : Icons.radio_button_unchecked,
        ),
    ]);
    if (selected == null || !context.mounted) return;
    if (selected < 0) {
      filter.values.remove(f);
    } else {
      filter.values[f] = options[selected];
      if (f == Facet.status &&
          const {'Alleen foto', 'Punten bewaard', 'Bevestigd'}.contains(options[selected])) {
        filter.open = false;
      }
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final from = filter.from, until = filter.until;
    final periodText = from == null || until == null
        ? 'Periode'
        : '${fmtDate(from, year: true)} – ${fmtDate(until, year: true)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 7,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              label: Text(periodText),
              selected: filter.dates,
              onSelected: (_) => period(context),
              avatar: const Icon(Icons.calendar_today_outlined, size: 16),
            ),
            FilterChip(
              label: Text(filter.values[Facet.card] ?? 'Kaarttype'),
              selected: filter.values.containsKey(Facet.card),
              onSelected: (_) => facet(context, Facet.card),
            ),
            ActionChip(
              label: const Text('Meer'),
              avatar: const Icon(Icons.tune, size: 18),
              onPressed: () async {
                final choice = await menu<Facet>(context, 'Filter op', [
                  for (final f in Facet.values.where(
                    (f) => f != Facet.card && (search || f != Facet.status),
                  ))
                    (
                      f,
                      filter.values[f] == null ? f.title : '${f.title} · ${filter.values[f]}',
                      Icons.filter_list_rounded,
                    ),
                ]);
                if (choice != null && context.mounted) await facet(context, choice);
              },
            ),
            if (search) ...[
              FilterChip(
                label: const Text('Open kaarten'),
                selected: filter.open,
                onSelected: (v) {
                  filter.open = v;
                  if (v &&
                      const {
                        'Alleen foto',
                        'Punten bewaard',
                        'Bevestigd',
                      }.contains(filter.values[Facet.status])) {
                    filter.values.remove(Facet.status);
                  }
                  refresh();
                },
              ),
            ],
          ],
        ),
        if (!filter.empty)
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final e in filter.values.entries.where((e) => e.key != Facet.card))
                InputChip(
                  label: Text(
                    '${e.key.title} · ${e.value.isEmpty ? 'Onbekend' : e.value}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: () {
                    filter.values.remove(e.key);
                    refresh();
                  },
                ),
              TextButton(
                onPressed: () {
                  filter.clear();
                  refresh();
                },
                child: const Text('Filters wissen'),
              ),
            ],
          ),
      ],
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen(this.book, {super.key, required this.filter});
  final Logbook book;
  final Filter filter;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Filter get filter => widget.filter;
  late final input = TextEditingController(text: filter.query);
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void refresh() {
    if (!mounted) return;
    if (input.text != filter.query) input.text = filter.query;
    setState(() {});
  }

  Future<void> fileSelection(Map<Sheet, int> preview, {required bool filed}) async {
    if (busy || preview.isEmpty) return;
    final size = plural(preview.length);
    final accepted = await confirm(
      context,
      filed ? '$size alleen als foto bewaren?' : '$size opnieuw controleren?',
      filed
          ? 'Alleen de losse foto’s in deze selectie gaan uit de wachtrij. Originelen en fotomeldingen blijven in Historiek. Kaarten met een beoordeling, notitie of score slaan we over.\n\nJe vindt de foto’s terug via Meer → Controlestatus → Alleen foto.'
          : 'De foto’s in deze selectie komen terug in de wachtrij. Er start geen scoreberekening.',
      filed ? 'Als foto bewaren' : 'Terug in wachtrij',
    );
    if (!mounted || !accepted) return;
    final messenger = ScaffoldMessenger.of(context);
    final book = widget.book;
    setState(() => busy = true);
    try {
      await protect(context, () async {
        final changed = await book.setPhotoSelection(preview, filed: filed);
        if (!mounted) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(filed ? '$size als foto bewaard.' : '$size heropend.'),
              persist: false,
              duration: const Duration(seconds: 8),
              action: SnackBarAction(
                label: 'Ongedaan maken',
                onPressed: () async {
                  if (!messenger.mounted) return;
                  try {
                    await book.setPhotoSelection(changed, filed: !filed);
                  } catch (e) {
                    if (messenger.mounted) {
                      messenger.showSnackBar(SnackBar(content: Text(readableError(e))));
                    }
                  }
                },
              ),
            ),
          );
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export(History h) async {
    final file = widget.book.temp('csv');
    setState(() => busy = true);
    try {
      await protect(context, () async {
        await widget.book.flush();
        await file.writeAsBytes(csvBytes(h), flush: true);
        final saved = await fileBridge.invokeMethod<bool>('save', {
          'name': 'Resultaten-${dayKey(DateTime.now())}.csv',
          'mime': 'text/csv',
          'path': file.path,
        });
        if (mounted && saved == true) {
          message(context, '${plural(h.confirmed.length)} geëxporteerd.');
        }
      });
    } finally {
      if (await file.exists()) await file.delete();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book, h = History(book.ordered, book.cards, filter);
    final reopen = filter.values[Facet.status] == 'Alleen foto';
    final ready = <Sheet, int>{
      if (filter.open || reopen)
        for (final entry in h.entries)
          if (reopen ? entry.card.canReopenTogether : entry.card.canFileTogether)
            entry.card: entry.card.generation,
    };
    return ListView.builder(
      padding: pad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: h.visits.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: input,
                textInputAction: TextInputAction.search,
                onChanged: (v) {
                  filter.query = v;
                  refresh();
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Locatie, kaart of notitie',
                  suffixIcon: input.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Zoektekst wissen',
                          onPressed: () {
                            filter.query = '';
                            refresh();
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
              smallGap,
              Filters(h, filter, refresh),
              smallGap,
              if (h.visits.isEmpty && book.visits.isEmpty) ...[
                gap,
                const Icon(Icons.collections_bookmark_outlined, size: 55),
                gap,
                const Text(
                  'Nog geen beurten geregistreerd.',
                  style: heading,
                  textAlign: TextAlign.center,
                ),
                gap,
                FilledButton.icon(
                  onPressed: () => addVisit(context, book),
                  icon: const Icon(Icons.add),
                  label: const Text('Mijn eerste beurt'),
                ),
              ] else if (h.visits.isEmpty &&
                  filter.open &&
                  filter.values.isEmpty &&
                  filter.query.isEmpty &&
                  !filter.dates &&
                  book.cards.any((c) => c.filed))
                Notice(
                  'Geen open kaarten. Je foto’s blijven bewaard in Historiek.',
                  action: () {
                    filter.open = false;
                    filter.values[Facet.status] = 'Alleen foto';
                    refresh();
                  },
                  label: 'Bewaarde foto’s bekijken',
                )
              else if (h.visits.isEmpty)
                Notice(
                  'Geen resultaten voor deze selectie.',
                  action: () {
                    filter.clear();
                    refresh();
                  },
                  label: 'Filters wissen',
                )
              else ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${plural(h.visits.length, 'beurt', 'beurten')} · ${plural(h.entries.length)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (h.confirmed.isNotEmpty)
                      TextButton.icon(
                        onPressed: busy ? null : () => export(h),
                        icon: const Icon(Icons.file_download_outlined),
                        label: Text('CSV · ${h.confirmed.length} bevestigd'),
                      ),
                  ],
                ),
                if (filter.open && h.entries.isNotEmpty) ...[
                  smallGap,
                  FilledButton.tonalIcon(
                    onPressed: busy
                        ? null
                        : () => reviewQueue(
                            context,
                            book,
                            h.entries.first.visit,
                            across: h.entries.map((e) => e.card).toList(),
                          ),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Selectie controleren'),
                  ),
                ],
                if (ready.isNotEmpty)
                  TextButton.icon(
                    onPressed: busy ? null : () => fileSelection(ready, filed: !reopen),
                    icon: Icon(reopen ? Icons.unarchive_outlined : Icons.photo_library_outlined),
                    label: Text(
                      reopen
                          ? 'Terug in wachtrij · ${plural(ready.length)}'
                          : 'Alleen als foto bewaren · ${plural(ready.length)}',
                    ),
                  ),
                if (h.confirmed.isNotEmpty)
                  Text(summary(h.confirmed.map((e) => e.card).toList()), style: heading),
                gap,
              ],
            ],
          );
        }
        final (v, cards) = h.visits[index - 1];
        final prev = index == 1 ? null : h.visits[index - 2].$1;
        final first =
            prev == null || prev.date.year != v.date.year || prev.date.month != v.date.month;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (first) ...[smallGap, Text(monthTitle(v.date), style: heading), smallGap],
              VisitRow(book, v, selection: cards),
            ],
          ),
        );
      },
    );
  }
}
