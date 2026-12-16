import 'dart:convert';

import '../../detection/analysis.dart';
import '../common.dart';
import '../review.dart';
import '../spec_fields.dart';

/// The picker needs a saved visit before Android can take over. Returning
/// without input should leave the journal exactly as it was.
Future<void> withVisit(Logbook book, Visit? visit, Future<void> Function(Visit) run) async {
  await book.flush();
  if (visit != null) {
    if (visit.closed || book.data.visits[visit.id] != visit) {
      throw const FormatException('Open de beurt opnieuw om kaarten toe te voegen.');
    }
    await run(visit);
    return;
  }
  final v = await book.newVisit();
  final initial = jsonEncode(v.json());
  try {
    await book.flush();
    await run(v);
  } finally {
    await book.flush();
    if (book.data.visits[v.id] == v &&
        book.forVisit(v.id).isEmpty &&
        book.prefs['input'] == null &&
        jsonEncode(v.json()) == initial) {
      await book.delete(v);
    }
  }
}

Future<void> enterCard(
  BuildContext context,
  Logbook book,
  Visit visit, {
  required bool manual,
  Revision? repeat,
}) async {
  final route = ModalRoute.of(context);
  final host = route?.subtreeContext ?? context;
  var perPoint = manual && repeat == null;
  Rule? lastRule;
  while (host.mounted &&
      route?.isCurrent != false &&
      !visit.closed &&
      identical(book.data.visits[visit.id], visit)) {
    final c = await book.addManual(visit, manual: manual, perPoint: perPoint, repeat: repeat);
    if (lastRule != null && c.work.spec.rule.version != lastRule.version) {
      c.work.spec.rule = lastRule;
      await book.save(c, edited: false);
    }
    final initial = jsonEncode(c.json());
    var another = false;
    final confirmed =
        host.mounted &&
        route?.isCurrent != false &&
        await showPage<bool>(host, ReviewScreen(book, c, onNext: () => another = true)) == true;
    await book.flush();
    if (!identical(book.data.cards[c.id], c)) return;
    // Discard only the untouched blank created by this invocation. In
    // particular, going back after Next must keep the previous confirmation.
    final result = c.active;
    if (result == null &&
        book.prefs['input'] == null &&
        !c.deferred &&
        c.work.photo == null &&
        c.work.marks.isEmpty &&
        c.work.entries.isEmpty &&
        jsonEncode(c.json()) == initial) {
      await book.delete(visit, only: c);
      return;
    }
    if (!confirmed || !another || result == null || c.dirty) return;
    // Only the explicit repeat action copies an earlier maximum. Next
    // continues the chosen input mode and paper type with a blank score.
    repeat = null;
    manual = result.work.manual;
    perPoint = manual && result.work.perPoint;
    lastRule = result.work.spec.rule;
  }
}

enum _Action {
  tap('Aanduiden', Icons.touch_app_outlined),
  score('Score', Icons.edit_note),
  camera('Camera', Icons.photo_camera_outlined),
  gallery('Foto’s', Icons.photo_library_outlined);

  const _Action(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// One set of actions in the same order on the start and visit screens.
class QuickAdd extends StatefulWidget {
  const QuickAdd(this.book, this.visit, {super.key, this.today = false});
  final Logbook book;
  final Visit? visit;
  final bool today;

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  _Action? busy;

  Future<void> start(_Action type) async {
    if (busy != null) return;
    final book = widget.book;
    final visit = widget.visit;
    // Publishing the new visit can replace this list item. The route itself
    // owns the flow and stays mounted until the user actually leaves it.
    final route = ModalRoute.of(context);
    final host = route?.subtreeContext ?? context;
    final input = Intake(book);
    ScaffoldMessenger.of(context).clearSnackBars();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = type);
    await protect(host, () async {
      if (input.busy) {
        message(context, 'De vorige selectie wordt nog bewaard.');
        return;
      }
      final queue = ProcessingQueue.of(book);
      if (input.pending != null) {
        final previous = book.data.visits[input.pending!['visit']];
        if (previous != null) {
          await selectPhotos(context, book, previous, camera: false, queued: queue.intake);
        } else {
          await input.resume(duplicate: (_) async => false, onImported: queue.intake);
          if (mounted) message(context, 'De eerdere beurt ontbreekt. Kies de foto opnieuw.');
        }
        return;
      }
      final current = widget.today && !DateUtils.isSameDay(visit?.date, DateTime.now())
          ? null
          : visit;
      await withVisit(book, current, (v) async {
        if (!host.mounted || route?.isCurrent == false) return;
        switch (type) {
          case _Action.tap:
          case _Action.score:
            await enterCard(host, book, v, manual: type == _Action.score);
          case _Action.camera:
          case _Action.gallery:
            final added = <Sheet>[];
            await selectPhotos(
              host,
              book,
              v,
              camera: type == _Action.camera,
              queued: (card) async {
                added.add(card);
                await queue.intake(card);
              },
            );
            if (!host.mounted || added.isEmpty || route?.isCurrent == false) return;
            if (added.length == 1) {
              // Return directly to this screen after one camera or gallery card.
              final card = added.single;
              if (book.data.cards[card.id] == card) {
                await showPage<bool>(host, ReviewScreen(book, card));
              }
            } else {
              message(host, '${plural(added.length)} bewaard. Tik op Nakijken om te starten.');
            }
        }
      });
    });
    if (mounted) setState(() => busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final input = Intake(widget.book);
    if (busy == null && input.pending != null && !input.busy) {
      return FilledButton.icon(
        icon: const Icon(Icons.restore),
        label: const Text('Fotokeuze hervatten'),
        onPressed: () => start(_Action.gallery),
      );
    }
    return LayoutBuilder(
      builder: (ctx, limits) {
        final scale = MediaQuery.textScalerOf(ctx).scale(16) / 16;
        final singleColumn = limits.maxWidth < 238 * scale;
        final vertical = !singleColumn && limits.maxWidth < 307 * scale;
        Widget action(_Action type) {
          final primary = type == _Action.tap;
          final label = Text(
            type.label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          );
          final icon = busy == type
              ? const Icon(Icons.hourglass_top_rounded, size: 23, semanticLabel: 'Even geduld')
              : Icon(type.icon, size: 23);
          return FilledButton(
            onPressed: busy != null ? null : () => start(type),
            style: FilledButton.styleFrom(
              backgroundColor: primary ? theme.colorScheme.primary : theme.colorScheme.surface,
              foregroundColor: primary ? theme.colorScheme.onPrimary : theme.colorScheme.primary,
              minimumSize: Size(0, singleColumn ? 52 : 60),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            ),
            child: vertical
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [icon, const SizedBox(height: 4), label],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      icon,
                      const SizedBox(width: 8),
                      Flexible(child: label),
                    ],
                  ),
          );
        }

        Widget pair(_Action first, _Action second) => singleColumn
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [action(first), smallGap, action(second)],
              )
            : Row(
                children: [
                  Expanded(child: action(first)),
                  const SizedBox(width: 10),
                  Expanded(child: action(second)),
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pair(_Action.tap, _Action.score),
            const SizedBox(height: 10),
            pair(_Action.camera, _Action.gallery),
          ],
        );
      },
    );
  }
}
