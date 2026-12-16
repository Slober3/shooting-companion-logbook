import 'common.dart';
import 'visit.dart';
import 'review.dart';
import 'album.dart';
import 'quick_preferences.dart';
import 'journal/quick_add.dart';
import 'journal/visit_actions.dart';
import 'journal/visit_time.dart';
import '../detection/paper.dart';

Future<void> addVisit(BuildContext context, Logbook book) => protect(
  context,
  () => withVisit(book, null, (v) async {
    if (context.mounted) await showPage<void>(context, VisitScreen(book, v, fresh: true));
  }),
);

class Journal extends StatelessWidget {
  const Journal(this.book, this.history, this.openCards, {super.key});
  final Logbook book;
  final VoidCallback history, openCards;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final ordered = book.ordered;
    final active = ordered
        .where((v) => !v.closed && DateUtils.isSameDay(v.date, today))
        .firstOrNull;
    final others = ordered.where((v) => v != active).take(4);
    final open = <String, List<Sheet>>{};
    for (final c in book.cards) {
      if (c.open && c.visit != active?.id) (open[c.visit] ??= []).add(c);
    }
    final queue = [for (final v in ordered) ...open[v.id] ?? <Sheet>[]];
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: pad,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              ordered.isNotEmpty ? 'Vandaag · ${fmtDate(today)}' : fullDate(today),
              style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
            if (ordered.isNotEmpty)
              TextButton.icon(
                onPressed: () => addVisit(context, book),
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Nieuwe beurt'),
              ),
          ],
        ),
        smallGap,
        QuickAdd(book, active, today: true),
        const SizedBox(height: 20),
        if (active != null) ...[ActivePanel(book, active), smallGap],
        if (queue.isNotEmpty) ReviewPanel(book, queue, openCards, compact: active != null),
        if (ordered.isEmpty)
          Panel(
            color: petrol,
            inset: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mijn eerste beurt',
                  style: TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.w700),
                ),
                smallGap,
                const Text(
                  'Je eerste kaart start de beurt voor vandaag.',
                  style: TextStyle(color: Colors.white, height: 1.4),
                ),
                smallGap,
                TextButton.icon(
                  onPressed: () => addVisit(context, book),
                  style: TextButton.styleFrom(foregroundColor: mint, padding: EdgeInsets.zero),
                  icon: const Icon(Icons.event_outlined, size: 20),
                  label: const Text('Andere datum of locatie'),
                ),
              ],
            ),
          ),
        if (ordered.isEmpty) InlinePreferences(book),
        if (ordered.isEmpty)
          TextButton.icon(
            onPressed: () => showPage(context, AlbumScreen(book)),
            icon: const Icon(Icons.folder_zip_outlined),
            label: const Text('Foto’s uit ZIP'),
          ),
        if (others.isNotEmpty) ...[
          smallGap,
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Recente beurten', style: heading),
              TextButton(onPressed: history, child: const Text('Alle beurten')),
            ],
          ),
          for (final v in others) ...[VisitRow(book, v), smallGap],
        ],
      ],
    );
  }
}

class ReviewPanel extends StatelessWidget {
  const ReviewPanel(this.book, this.queue, this.openCards, {required this.compact, super.key});
  final Logbook book;
  final List<Sheet> queue;
  final VoidCallback openCards;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return TextButton.icon(
        onPressed: openCards,
        icon: const Icon(Icons.inbox_outlined),
        label: Text('Alle open kaarten · ${book.cards.where((c) => c.open).length}'),
      );
    }
    final first =
        queue
            .where(
              (c) =>
                  !c.deferred && (!book.photoAnalysisEnabled || (!c.inspecting && c.job == null)),
            )
            .firstOrNull ??
        queue.first;
    final visit = book.data.visits[first.visit]!;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Thumbnail(book, first.work.photo, turns: first.work.turns),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${plural(queue.length)} open', style: heading),
                    Text(
                      'Verder met ${fmtDate(visit.date, year: true)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          smallGap,
          Pair(
            FilledButton(
              onPressed: () => reviewQueue(context, book, visit, start: first, across: queue),
              child: const Text('Nakijken'),
            ),
            TextButton(onPressed: openCards, child: const Text('Alle open kaarten')),
            breakAt: 286,
          ),
        ],
      ),
    );
  }
}

class ActivePanel extends StatelessWidget {
  const ActivePanel(this.book, this.v, {super.key});
  final Visit v;
  final Logbook book;

  @override
  Widget build(BuildContext context) {
    final cards = book.forVisit(v.id);
    final open = cards.where((c) => c.open).length;
    final done = cards.where((c) => c.active != null).length;
    void show() => showPage(context, VisitScreen(book, v));
    return Panel(
      color: petrol,
      inset: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: show,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v.place.trim().isEmpty ? 'ACTIEVE BEURT' : v.title,
                        style: v.place.trim().isEmpty
                            ? eyebrow.copyWith(color: mint)
                            : const TextStyle(color: mint, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        done > 0 ? summary(cards) : plural(cards.length),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 23,
                          color: Colors.white,
                        ),
                      ),
                      if (done > 0 || open > 0)
                        Text(
                          [
                            if (done > 0) plural(cards.length),
                            if (open > 0) '$open open',
                          ].join(' · '),
                          style: const TextStyle(color: Colors.white),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Beurt verwijderen',
                  onPressed: () => removeVisit(context, book, v),
                  icon: const Icon(Icons.delete_outline, color: mint),
                ),
              ],
            ),
          ),
          if (v.startedAt != null) VisitTime(book, v, onPetrol: true),
          if (cards.isNotEmpty) ...[
            gap,
            SizedBox(
              height: 64,
              child: ListView.separated(
                key: ValueKey(cards.last.id),
                scrollDirection: Axis.horizontal,
                itemCount: cards.length,
                separatorBuilder: (_, _) => const SizedBox(width: 9),
                itemBuilder: (_, i) {
                  // Keep the latest card in view after each successful capture.
                  final index = cards.length - i - 1;
                  final c = cards[index];
                  final doubt =
                      (book.photoAnalysisEnabled || c.work.photo == null) && c.work.unresolved;
                  final score =
                      c.active?.outcome.total.toString() ??
                      (c.work.perPoint ? c.work.pointResult?.total.toString() ?? '' : c.work.total);
                  return Semantics(
                    label: 'Kaart ${index + 1}, ${journalStatus(book, c)}',
                    button: true,
                    child: GestureDetector(
                      onTap: () => showPage<bool>(context, ReviewScreen(book, c)),
                      child: Stack(
                        children: [
                          if (c.work.photo == null)
                            Container(
                              width: 64,
                              height: 64,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xffe6f4ee),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Center(
                                child: score.isEmpty
                                    ? const Icon(Icons.edit_note, color: ink)
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          score,
                                          style: const TextStyle(
                                            fontSize: 23,
                                            fontWeight: FontWeight.w800,
                                            color: ink,
                                          ),
                                        ),
                                      ),
                              ),
                            )
                          else
                            Thumbnail(book, c.work.photo, size: 64, turns: c.work.turns),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: CircleAvatar(
                              radius: 10,
                              backgroundColor: doubt
                                  ? ochre
                                  : c.open
                                  ? Colors.white
                                  : mint,
                              child: Icon(
                                c.filed
                                    ? Icons.photo_outlined
                                    : doubt
                                    ? Icons.question_mark
                                    : c.open
                                    ? Icons.schedule
                                    : Icons.check,
                                color: ink,
                                size: 14,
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
          ],
          gap,
          if (open > 0)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: mint, foregroundColor: ink),
              onPressed: () => reviewQueue(context, book, v),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text('${plural(open)} nakijken'),
            ),
          Pair(
            TextButton(
              style: TextButton.styleFrom(foregroundColor: mint),
              onPressed: show,
              child: const Text('Beurt openen'),
            ),
            CloseVisitButton(book, v, onPetrol: true),
            breakAt: 284,
          ),
        ],
      ),
    );
  }
}

String summary(List<Sheet> list) {
  final active = list.map((c) => c.active).whereType<Revision>().toList();
  if (active.isEmpty) return 'Geen bevestigde score';
  if (active.length > 1 &&
      (active.first.cohort == null || active.map((r) => r.cohort).toSet().length != 1)) {
    return '${active.length} bevestigd';
  }
  if (active.length == 1 && active.single.outcome.maximum == null) {
    return plural(active.single.outcome.total, 'punt', 'punten');
  }
  final a = active.fold(0, (sum, r) => sum + r.outcome.total);
  final b = active.fold(0, (sum, r) => sum + r.outcome.maximum!);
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
        else if (book.photoAnalysisEnabled && suggestion(c) != null)
          'Voorstel · ${suggestion(c)!.name}',
    };
    final detail = choices.length == 1
        ? choices.first
        : choices.isNotEmpty
        ? 'Meerdere kaarttypen'
        : null;
    final done = list.where((c) => c.active != null).length;
    final waiting = book.photoAnalysisEnabled
        ? list.where((c) => c.inspecting || c.job != null).length
        : 0;
    final date = fmtDate(visit.date, year: true);
    final duration = visit.durationAt(DateTime.now());
    return Panel(
      tap: () => showPage(context, VisitScreen(book, visit)),
      inset: 13,
      child: Row(
        children: [
          Thumbnail(book, first?.work.photo, size: 62, turns: first?.work.turns ?? 0),
          const SizedBox(width: 10),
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
                    if (!visit.closed) 'Actief',
                    if (duration != null) timeSpan(duration),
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
          IconButton(
            tooltip: 'Beurt beheren',
            onPressed: () async {
              final action = await menu(context, date, [
                ('open', 'Beurt openen', Icons.open_in_new),
                ('toggle', visit.closed ? 'Heropenen' : 'Beurt afsluiten', Icons.done_all),
                ('delete', 'Beurt verwijderen', Icons.delete_outline),
              ]);
              if (!context.mounted || action == null) return;
              switch (action) {
                case 'open':
                  await showPage(context, VisitScreen(book, visit));
                case 'toggle':
                  await toggleVisit(context, book, visit);
                case 'delete':
                  await removeVisit(context, book, visit);
              }
            },
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
    );
  }
}
