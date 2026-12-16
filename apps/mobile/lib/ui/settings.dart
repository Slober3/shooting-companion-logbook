import 'dart:io';

import 'common.dart';
import 'quick_preferences.dart';
import '../backup/archive.dart';
import 'album.dart';

class Settings extends StatefulWidget {
  const Settings(this.book, {super.key});
  final Logbook book;
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  Logbook get book => widget.book;
  String? progress;
  void status(String? value) {
    if (mounted) setState(() => progress = value);
  }

  Future<void> transfer({required bool restore}) async {
    if (progress != null) return;
    final file = book.temp('sclog');
    final backup = Backup(book);
    CheckedBackup? preview;
    status('Voorbereiden…');
    try {
      if (book.prefs['input'] != null || book.cards.any((c) => c.job != null || c.inspecting)) {
        throw const FormatException('Rond de fotoselectie en verwerking eerst af.');
      }
      await book.flush();
      if (restore) {
        status('Kies een lokaal .sclog-bestand…');
        if (await fileBridge.invokeMethod<bool>('open', {'path': file.path}) != true) return;
      }
      if (!mounted) return;
      final pw = await askText(
        context,
        restore ? 'Back-up ontgrendelen' : 'Back-up beveiligen',
        secret: true,
        repeat: !restore,
        hint: restore ? 'Je huidige logboek blijft behouden tot je het herstel bevestigt.' : 'Minstens 10 tekens. Bewaar dit wachtwoord apart. Het kan niet worden opgevraagd of hersteld.',
      );
      if (pw == null || !mounted) return;
      if (restore) {
        status('Back-up en alle fotohashes controleren…');
        final data = await backup.inspectBackup(file, pw);
        preview = data;
        if (!mounted) return;
        status('Inhoud gecontroleerd');
        final accept = await confirm(
          context,
          'Logboek vervangen?',
          'Back-up van ${fmtDate(DateTime.parse(data.created).toLocal(), year: true)}\n\n'
              '${plural(data.visits, 'beurt', 'beurten')} · ${plural(data.cards)}\n'
              '${data.photos} originele foto’s\n${data.confirmed} bevestigd · ${data.open} open\n\n'
              'Je huidige ${plural(book.cards.length)} en instellingen worden vervangen. Maak eerst een eigen back-up als je ze wilt behouden.',
          'Logboek vervangen',
          danger: true,
        );
        if (!accept) return;
        status('Gecontroleerde gegevens herstellen…');
        await backup.restoreBackup(data, confirmed: true);
        if (mounted) message(context, 'Hersteld · ${plural(data.cards)} en ${data.photos} foto’s.');
      } else {
        status('Beurten en foto’s versleutelen…');
        await backup.create(file, pw);
        if (!mounted) return;
        status('Kies waar je de back-up wilt bewaren…');
        final ok = await fileBridge.invokeMethod<bool>('save', {
          'name': 'Shooting-Companion-${dayKey(DateTime.now())}.sclog',
          'mime': 'application/octet-stream',
          'path': file.path,
        });
        if (mounted && ok == true) message(context, 'Volledige back-up bewaard.');
      }
    } catch (error) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: Text(restore ? 'Niet hersteld' : 'Back-up niet bewaard'),
            content: Text('${readableError(error)} De inhoud van je logboek is behouden.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Sluiten')),
            ],
          ),
        );
      }
    } finally {
      try {
        await preview?.discard();
        if (await file.exists()) await file.delete();
      } on FileSystemException {
        /* App-owned temporary files are cleared at next launch. */
      }
      status(null);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: progress == null,
    child: Scaffold(
      appBar: AppBar(title: const Text('Instellingen')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: book,
          builder: (_, _) => progress != null
              ? Center(
                  child: Padding(
                    padding: pad,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        gap,
                        Text(progress!, textAlign: TextAlign.center, style: heading),
                        gap,
                        const Text(
                          'Houd de app open. Grote fotoarchieven vragen meer tijd.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: pad,
                  children: [
                    Panel(
                      inset: 4,
                      child: ListTile(
                        leading: const Icon(Icons.tune),
                        title: const Text('Standaardkaart en afstand'),
                        subtitle: Text(
                          [
                            book.preferredRule?.name ?? 'Automatisch',
                            if (book.preferredDistance.isNotEmpty) '${book.preferredDistance} m',
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => editPreferences(context, book),
                      ),
                    ),
                    gap,
                    const Text('Foto’s en kaarten', style: heading),
                    smallGap,
                    Panel(
                      inset: 4,
                      child: Column(
                        children: [
                          SwitchListTile(
                            title: const Text('Foto’s automatisch analyseren'),
                            subtitle: const Text(
                              'Standaard uit. Herkenning op papier is nog niet gevalideerd. Controleer elk voorstel en de schaal.',
                            ),
                            value: book.photoAnalysisEnabled,
                            onChanged: (value) =>
                                protect(context, () => book.setPref('experimental', value)),
                          ),
                          ListTile(
                            leading: const Icon(Icons.layers_outlined),
                            title: const Text('Kaartprofielen en teststatus'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => showPage(context, Profiles(book)),
                          ),
                          SwitchListTile(
                            title: const Text('Recente keuzes voorstellen'),
                            subtitle: const Text(
                              'Locatie en standaardkeuzes van de laatste beurt.',
                            ),
                            value: book.prefs['recent'] != false,
                            onChanged: (value) =>
                                protect(context, () => book.setPref('recent', value)),
                          ),
                        ],
                      ),
                    ),
                    gap,
                    const Text('Back-up en herstel', style: heading),
                    smallGap,
                    Panel(
                      inset: 5,
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.lock_outline),
                            title: const Text('Volledige back-up maken'),
                            subtitle: Text(
                              '${plural(book.cards.length)} · ${book.data.photos.length} originele foto’s',
                            ),
                            onTap: () => transfer(restore: false),
                          ),
                          ListTile(
                            leading: const Icon(Icons.restore_rounded),
                            title: const Text('Back-up herstellen'),
                            subtitle: const Text('Eerst controleren, daarna vervangen'),
                            onTap: () => transfer(restore: true),
                          ),
                        ],
                      ),
                    ),
                    smallGap,
                    const Text(
                      'Alleen .sclog van deze app. Bewaar een kopie buiten de appmap. Kies een lokale map om offline te blijven. CSV in Historiek bevat alleen resultaten en is leesbaar zonder wachtwoord.',
                      style: TextStyle(fontSize: 14),
                    ),
                    gap,
                    Panel(
                      inset: 4,
                      child: ListTile(
                        leading: const Icon(Icons.folder_zip_outlined),
                        title: const Text('Foto’s uit ZIP toevoegen'),
                        subtitle: const Text('Per opnamedag, met voorvertoning'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showPage(context, AlbumScreen(book)),
                      ),
                    ),
                    gap,
                    const Text('Uiterlijk', style: heading),
                    smallGap,
                    Panel(
                      inset: 4,
                      child: Column(
                        children: [
                          for (final mode in ThemeMode.values)
                            ListTile(
                              leading: Icon(
                                [
                                  Icons.brightness_auto_outlined,
                                  Icons.light_mode_outlined,
                                  Icons.dark_mode_outlined,
                                ][mode.index],
                              ),
                              title: Text(['Systeem', 'Licht', 'Donker'][mode.index]),
                              trailing: mode.name == (book.prefs['theme'] ?? 'system')
                                  ? const Icon(Icons.check)
                                  : null,
                              onTap: () => protect(context, () => book.setPref('theme', mode.name)),
                            ),
                        ],
                      ),
                    ),
                    gap,
                    const Notice(
                      'Dit logboek werkt op je toestel, zonder account of automatische cloudback-up. Verwijder je de app, dan verdwijnen de lokale gegevens.',
                    ),
                    gap,
                    ListTile(
                      title: const Text('Shooting Companion · 0.2.0'),
                      subtitle: const Text('Proefversie · licenties'),
                      trailing: const Icon(Icons.info_outline),
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'Shooting Companion',
                        applicationVersion: '0.2.0',
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ),
  );
}

class Profiles extends StatelessWidget {
  const Profiles(this.book, {super.key});
  final Logbook book;
  @override
  Widget build(BuildContext context) {
    final custom = {
      for (final c in book.cards)
        if (c.work.spec.rule.key.startsWith('eigen/')) c.work.spec.rule.name,
      for (final v in book.visits)
        if (v.defaults.rule.key.startsWith('eigen/')) v.defaults.rule.name,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Kaartprofielen')),
      body: SafeArea(
        child: ListView(
          padding: pad,
          children: [
            const Notice(
              'Alle berekende scores zijn indicatief. De fotovoorstellen zijn experimenteel en nog niet gevalideerd op onafhankelijke echte kaarten.',
              warn: true,
            ),
            gap,
            for (final r in Rule.builtIn) ...[
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: heading),
                    smallGap,
                    Text('Versie ${r.target!.profileVersion} · middelpunt of lijncontact'),
                    Text(
                      '${formatNumber(r.target!.physicalCardWidthMm)} × ${formatNumber(r.target!.physicalCardHeightMm)} mm · meetprofiel ${formatNumber(r.gauge!)} mm',
                    ),
                    smallGap,
                    Text(r.edition),
                    if (r.isBr)
                      const Text(
                        '25 wedstrijdvakken, maximaal 250. De laagste score per vak telt. Proefroosjes tellen niet mee. Geen strafpunten.',
                      ),
                    smallGap,
                    SelectableText(r.source, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              smallGap,
            ],
            gap,
            const Text('Eigen kaarten', style: heading),
            const Text(
              'Kies bij een beurt of kaart voor Eigen kaart toevoegen. Bij een eigen of onbekend profiel kun je de foto en een bekend totaal bewaren.',
            ),
            for (final name in custom)
              ListTile(title: Text(name), subtitle: const Text('Handmatig')),
          ],
        ),
      ),
    );
  }
}
