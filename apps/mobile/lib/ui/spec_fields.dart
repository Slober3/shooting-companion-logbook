import 'common.dart';
import 'quick_preferences.dart';

Future<Rule?> chooseRule(BuildContext context, Logbook book) async {
  final custom = {
    for (final c in book.cards)
      if (c.work.spec.rule.key.startsWith('eigen/')) c.work.spec.rule.key: c.work.spec.rule,
    for (final v in book.visits)
      if (v.defaults.rule.key.startsWith('eigen/')) v.defaults.rule.key: v.defaults.rule,
  };
  final rules = [...Rule.builtIn, ...custom.values, Rule.unknown];
  final key = await menu<String>(context, 'Kaarttype', [
    for (final r in rules)
      (
        r.key,
        r.name,
        r.isBr
            ? Icons.grid_view_rounded
            : r.known
            ? Icons.radio_button_checked
            : Icons.help_outline,
      ),
    ('add', 'Eigen kaart toevoegen', Icons.add),
  ]);
  if (key == null || !context.mounted) return null;
  if (key != 'add') return rules.firstWhere((r) => r.key == key);
  final name = await askText(
    context,
    'Eigen kaart',
    hint: 'Je kunt een foto bewaren en zelf het bekende resultaat invoeren.',
  );
  return name == null ? null : Rule.custom(name);
}

Future<String?> chooseMeasure(BuildContext context) async {
  final choice = await menu<String>(context, 'Scoreprofiel', [
    ('.22 LR', '.22 LR', Icons.verified_outlined),
    (Spec.mixed, Spec.mixed, Icons.shuffle_rounded),
    ('', 'Middelpunt · alle kaarten', Icons.adjust),
    ('custom', 'Ander profiel · handmatig', Icons.edit_outlined),
  ]);
  if (choice == 'custom' && context.mounted) return askText(context, 'Naam scoreprofiel');
  return choice;
}

class SpecFields extends StatefulWidget {
  const SpecFields(
    this.book,
    this.spec,
    this.change, {
    super.key,
    this.discipline = true,
    this.onReset,
  });
  final Logbook book;
  final Spec spec;
  final VoidCallback change;
  final Future<bool> Function()? onReset;
  final bool discipline;
  @override
  State<SpecFields> createState() => _SpecFieldsState();
}

class _SpecFieldsState extends State<SpecFields> {
  Spec get s => widget.spec;
  void commit() {
    setState(() {});
    widget.change();
  }

  Future<void> rule() async {
    final r = await chooseRule(context, widget.book);
    if (!mounted || r == null || s.rule.version == r.version) return;
    if (widget.onReset != null && !await widget.onReset!()) return;
    if (!mounted) return;
    s.rule = r;
    commit();
  }

  Future<void> measure() async {
    final value = await chooseMeasure(context);
    if (!mounted || value == null || value == s.measure) return;
    if (widget.onReset != null && !await widget.onReset!()) return;
    if (!mounted) return;
    s.measure = value;
    commit();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Panel(
        inset: 4,
        child: Column(
          children: [
            ListTile(
              title: const Text('Kaarttype'),
              subtitle: Text(s.rule.known ? s.rule.name : 'Later kiezen'),
              leading: Icon(
                s.rule.isBr ? Icons.grid_view_rounded : Icons.radio_button_checked_outlined,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: rule,
            ),

            ListTile(
              title: const Text('Scoreprofiel'),
              subtitle: Text(s.measure.isEmpty ? 'Middelpunt' : s.measure),
              leading: const Icon(Icons.tune),
              trailing: const Icon(Icons.chevron_right),
              onTap: measure,
            ),
          ],
        ),
      ),
      if (s.rule.isBr) ...[
        smallGap,
        const Notice('BR50 · 25 vakken, maximaal 250 punten. Geen strafpunten.'),
      ],
      if (s.measure == Spec.mixed) ...[
        smallGap,
        const Notice('Bij gemengde kaarten telt het middelpunt per markering.'),
      ],
      gap,
      DistanceInput(s.distance, (v) {
        s.distance = v;
        commit();
      }),
      if (s.distance.trim().isNotEmpty && s.meters == null)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Notice('Ongeldige afstand. De afstand blijft onbekend.', warn: true),
        ),
      if (widget.discipline) ...[
        gap,
        Field('Discipline', s.discipline, (v) {
          s.discipline = v;
          commit();
        }, hint: 'Optioneel'),
      ],
    ],
  );
}

class SaveStatus extends StatelessWidget {
  const SaveStatus(this.book, {super.key});
  final Logbook book;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (c, _) => book.error != null
        ? Notice(book.error!, warn: true, action: () => protect(c, book.retry))
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.save_outlined, size: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Text('Automatisch lokaal bewaren', style: Theme.of(c).textTheme.bodySmall),
              ),
            ],
          ),
  );
}

Future<void> selectPhotos(
  BuildContext context,
  Logbook book,
  Visit visit, {
  required bool camera,
  Sheet? sheet,
  bool reference = false,
  VoidCallback? after,
  OnImported? queued,
}) async {
  final input = Intake(book);
  if (input.busy) {
    message(context, 'De vorige selectie wordt nog bewaard.');
    return;
  }
  if (!reference &&
      sheet != null &&
      input.pending == null &&
      (sheet.work.marks.isNotEmpty || sheet.work.anchor != null) &&
      !await confirm(
        context,
        'Andere scorefoto kiezen?',
        'De uitlijning en de losse markeringen horen bij de huidige kaart. De vorige foto en bevestigde resultaten blijven beschikbaar.',
        'Foto kiezen',
      )) {
    return;
  }
  if (!context.mounted) return;
  Future<bool> duplicate(String hash) async =>
      context.mounted &&
      await confirm(
        context,
        'Deze foto is al bewaard',
        'Wil je met dezelfde afbeelding een extra kaart registreren?',
        'Extra kaart',
      );
  final errors = input.pending != null
      ? await input.resume(duplicate: duplicate, onImported: queued)
      : await input.choose(
          visit,
          camera: camera,
          sheet: sheet,
          reference: reference,
          duplicate: duplicate,
          onImported: queued,
        );
  if (!context.mounted) return;
  if (errors.isNotEmpty) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Controleer de fotokeuze'),
        content: Text(errors.join('\n')),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Sluiten'))],
      ),
    );
  }
  if (context.mounted) after?.call();
}

class PhotoActions extends StatefulWidget {
  const PhotoActions(
    this.book,
    this.visit, {
    super.key,
    this.sheet,
    this.reference = false,
    this.after,
    this.queued,
  });
  final Logbook book;
  final Visit visit;
  final Sheet? sheet;
  final bool reference;
  final VoidCallback? after;
  final OnImported? queued;
  @override
  State<PhotoActions> createState() => _PhotoActionsState();
}

class _PhotoActionsState extends State<PhotoActions> {
  bool busy = false;
  Future<void> select(bool camera) async {
    if (busy) return;
    setState(() => busy = true);
    FocusManager.instance.primaryFocus?.unfocus();
    await protect(context, () async {
      await selectPhotos(
        context,
        widget.book,
        widget.visit,
        camera: camera,
        sheet: widget.sheet,
        reference: widget.reference,
        queued: widget.queued,
        after: widget.after,
      );
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => busy
      ? const Column(
          children: [LinearProgressIndicator(), smallGap, Text('Foto’s lokaal bewaren…')],
        )
      : widget.book.prefs['input'] != null
      ? OutlinedButton.icon(
          onPressed: () => select(false),
          icon: const Icon(Icons.restore),
          label: const Text('Invoer hervatten'),
        )
      : Pair(
          FilledButton.icon(
            onPressed: () => select(true),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Camera'),
          ),
          OutlinedButton.icon(
            onPressed: () => select(false),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Galerij'),
          ),
          breakAt: 280,
        );
}
