import '../common.dart';

/// Closing is reversible. Keep every pending review in the same visit.
Future<void> toggleVisit(BuildContext context, Logbook book, Visit visit) async {
  final messenger = ScaffoldMessenger.of(context);
  final wasClosed = visit.closed;
  final original = Visit.read(visit.json());
  await protect(context, () async {
    await book.flush();
    if (visit.closed != wasClosed || book.data.visits[visit.id] != visit) return;
    if (Intake(book).pending?['visit'] == visit.id) {
      throw const FormatException('Rond eerst de fotokeuze af.');
    }
    visit.closed = !wasClosed;
    await book.saveVisit(visit);
    await book.flush();
    if (!messenger.mounted) return;
    final open = book.forVisit(visit.id).where((c) => c.open).length;
    final text = wasClosed
        ? 'Beurt heropend.'
        : open == 0
        ? 'Beurt afgesloten.'
        : 'Beurt afgesloten. ${plural(open)} nog open in Historiek.';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          persist: false,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Ongedaan maken',
            onPressed: () async {
              if (visit.closed == wasClosed || book.data.visits[visit.id] != visit) return;
              visit.restoreTiming(original);
              await book.saveVisit(visit);
            },
          ),
        ),
      );
  });
}

Future<void> removeVisit(
  BuildContext context,
  Logbook book,
  Visit visit, {
  bool popPage = false,
}) async {
  await protect(context, () async {
    await book.flush();
    if (!context.mounted || book.data.visits[visit.id] != visit) return;
    if (Intake(book).pending?['visit'] == visit.id) {
      throw const FormatException('Rond eerst de fotokeuze af.');
    }
    final cards = book.forVisit(visit.id);
    final photos = {for (final c in cards) ...c.photos}.length;
    final detail = [
      fmtDate(visit.date, year: true),
      if (visit.place.trim().isNotEmpty) visit.title,
    ].join(' · ');
    final yes = await confirm(
      context,
      'Hele beurt verwijderen?',
      '$detail\n\n${plural(cards.length)} en ${plural(photos, 'gekoppelde foto', 'gekoppelde foto’s')} worden uit deze beurt verwijderd. Foto’s die ook bij andere beurten horen blijven bewaard.\n\nDit kan niet ongedaan worden gemaakt.',
      'Verwijderen',
      danger: true,
    );
    if (!yes || !context.mounted || book.data.visits[visit.id] != visit) return;
    if (Intake(book).pending?['visit'] == visit.id ||
        book.forVisit(visit.id).length != cards.length) {
      throw const FormatException('De beurt is gewijzigd. Controleer de kaarten opnieuw.');
    }
    final nav = Navigator.of(context);
    await book.delete(visit);
    if (popPage && context.mounted) nav.pop();
  });
}

class CloseVisitButton extends StatelessWidget {
  const CloseVisitButton(this.book, this.visit, {super.key, this.onPetrol = false});

  final Logbook book;
  final Visit visit;
  final bool onPetrol;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      foregroundColor: onPetrol ? Colors.white : null,
      minimumSize: const Size(0, 48),
    ),
    onPressed: () => toggleVisit(context, book, visit),
    icon: Icon(visit.closed ? Icons.lock_open_outlined : Icons.done_all, size: 20),
    label: Text(visit.closed ? 'Heropenen' : 'Beurt afsluiten', textAlign: TextAlign.center),
  );
}
