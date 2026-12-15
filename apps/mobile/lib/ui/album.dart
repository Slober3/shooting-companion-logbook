import 'dart:io';

import 'common.dart';
import '../media/album.dart';
import '../detection/analysis.dart';

class AlbumScreen extends StatefulWidget {
  const AlbumScreen(this.book, {super.key});
  final Logbook book;
  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  Album? album;
  String? status, error;
  double? fraction;
  Logbook get book => widget.book;
  void showProgress(String? text, {double? value}) {
    if (mounted) {
      setState(() {
        status = text;
        fraction = value;
      });
    }
  }

  Future<void> open() async {
    if (status != null) return;
    final zip = book.temp('zip');
    showProgress('Kies een fotoarchief');
    try {
      error = null;
      if (await fileBridge.invokeMethod<bool>('open', {'path': zip.path}) != true) return;
      await album?.close();
      album = null;
      showProgress('Foto’s uitpakken…');
      final result = await Album.inspect(
        book,
        zip,
        progress: (i, n) => showProgress('Foto $i van $n controleren', value: i / n),
      );
      if (mounted) {
        album = result;
      } else {
        await result.close();
      }
    } catch (e) {
      error = readableError(e);
    } finally {
      try {
        if (await zip.exists()) await zip.delete();
      } on FileSystemException {
        /* lifecycle cleanup */
      }
      showProgress(null);
    }
  }

  Future<void> add() async {
    final a = album!;
    final days = a.selection.map((f) => dayKey(f.date ?? a.missingDate!)).toSet().length;
    final count = a.selection.length;
    final yes = await confirm(
      context,
      '${plural(count, 'foto', 'foto’s')} toevoegen?',
      '${plural(days, 'nieuwe beurt', 'nieuwe beurten')} in Historiek, één per gekozen dag. Elke foto begint als losse kaart met een onbekend of gemengd profiel. Eerdere beurten blijven behouden.',
      'Toevoegen',
    );
    if (!yes || !mounted) return;
    showProgress('Originelen controleren en bewaren…');
    try {
      final cards = await a.commit(confirmed: true);
      ProcessingQueue.of(book).inspectImported(cards);
      if (!mounted) return;
      message(context, '${plural(cards.length)} toegevoegd. Je vindt ze in Historiek.');
      album = null;
      showProgress(null);
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      error = readableError(e);
    } finally {
      album = null;
      await a.close();
      showProgress(null);
    }
  }

  @override
  void dispose() {
    album?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = album;
    final busy = status != null;
    final count = a?.selection.length ?? 0;
    final groups = a?.groups.entries.toList() ?? [];
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Foto’s uit ZIP')),
        bottomNavigationBar: busy
            ? null
            : ActionBar(
                child: a == null || a.images.isEmpty
                    ? FilledButton.icon(
                        onPressed: open,
                        icon: const Icon(Icons.folder_zip_outlined),
                        label: const Text('Kies ZIP-bestand'),
                      )
                    : FilledButton(
                        onPressed: count == 0 ? null : add,
                        child: Text('${plural(count, 'foto', 'foto’s')} toevoegen'),
                      ),
              ),
        body: SafeArea(
          child: ListView.builder(
            padding: pad,
            itemCount: busy ? 1 : groups.length + 1,
            itemBuilder: (context, index) {
              if (busy) {
                return Column(
                  children: [
                    gap,
                    LinearProgressIndicator(value: fraction),
                    gap,
                    Text(status!, style: heading),
                  ],
                );
              }
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) ...[Notice(error!, warn: true), gap],
                    if (a == null) ...[
                      const Text('Van fotoarchief naar logboek', style: heading),
                      gap,
                      const Text(
                        'Kies een lokale ZIP met foto’s. Controleer de indeling en vink de beelden aan die je wilt bewaren. Je wijzigingen worden pas na bevestiging opgeslagen.',
                      ),
                      gap,
                      const Notice(
                        'Eén nieuwe beurt per kalenderdag. De opnametijd krijgt voorrang op de bestandsnaam. Je kunt de datum achteraf aanpassen.',
                      ),
                      gap,
                      const Text(
                        'JPEG, PNG, HEIC of WebP. Maximaal 500 foto’s, 64 MiB per bestand en 2 GiB uitgepakt. De app slaat dubbele originelen over.',
                      ),
                    ] else ...[
                      Text(
                        '${a.images.length} nieuw · ${a.duplicates} dubbel · ${a.skipped} overgeslagen',
                        style: heading,
                      ),
                      smallGap,
                      if (a.images.isEmpty)
                        Notice(
                          a.duplicates > 0 && a.skipped == 0
                              ? 'Alle foto’s staan al in je logboek. Er is niets toegevoegd.'
                              : 'Geen nieuwe bruikbare foto’s in deze ZIP. Controleer het bestand en probeer opnieuw.',
                          warn: a.skipped > 0,
                        )
                      else
                        const Text(
                          'Nieuwe kaarten blijven gemengd of onbekend. Bevestig zelf de kaart en eventuele score.',
                        ),
                      if (a.images.isNotEmpty)
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => setState(() {
                                for (final f in a.images) {
                                  f.selected = true;
                                }
                              }),
                              child: const Text('Alles kiezen'),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                for (final f in a.images) {
                                  f.selected = false;
                                }
                              }),
                              child: const Text('Niets kiezen'),
                            ),
                            TextButton(onPressed: open, child: const Text('Ander archief')),
                          ],
                        ),
                      if (a.images.any((f) => f.date == null))
                        Notice(
                          a.missingDate == null
                              ? 'Foto’s zonder datum blijven buiten de selectie tot je een datum kiest.'
                              : 'Datum voor ontbrekende gegevens · ${fmtDate(a.missingDate!, year: true)}',
                          warn: a.missingDate == null,
                          label: 'Datum kiezen',
                          action: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: a.missingDate ?? DateTime.now(),
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                            );
                            if (mounted && date != null) setState(() => a.missingDate = date);
                          },
                        ),
                      gap,
                    ],
                  ],
                );
              }
              final day = groups[index - 1], items = day.value;
              final n = items.where((f) => f.selected).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Panel(
                  inset: 11,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CheckboxListTile(
                        tristate: true,
                        contentPadding: EdgeInsets.zero,
                        value: n == 0
                            ? false
                            : n == items.length
                            ? true
                            : null,
                        title: Text(
                          day.key.isEmpty
                              ? 'Datum ontbreekt'
                              : fmtDate(DateTime.parse(day.key), year: true),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '$n / ${items.length} · ${items.map((f) => f.dateSource).toSet().join(', ')}',
                        ),
                        onChanged: (v) => setState(() {
                          for (final f in items) {
                            f.selected = n != items.length;
                          }
                        }),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (i, item) in items.indexed)
                            Semantics(
                              label: 'Foto ${i + 1} op ${day.key}',
                              button: true,
                              selected: item.selected,
                              child: InkWell(
                                onTap: () => setState(() => item.selected = !item.selected),
                                child: Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: Image.file(
                                        File(item.thumb.path),
                                        width: 116,
                                        height: 110,
                                        fit: BoxFit.contain,
                                        cacheWidth: 220,
                                      ),
                                    ),
                                    Positioned(
                                      top: 2,
                                      right: 2,
                                      child: CircleAvatar(
                                        radius: 12,
                                        backgroundColor: item.selected ? petrol : Colors.white,
                                        child: Icon(
                                          item.selected ? Icons.check : Icons.remove,
                                          size: 16,
                                          color: item.selected ? Colors.white : ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
