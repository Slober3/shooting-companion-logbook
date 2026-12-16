import 'dart:io';

import 'common.dart';
import 'review/group.dart';
import 'partial_alignment.dart';
import 'review/entry.dart';
import 'review/history.dart';
export 'review/history.dart';
import 'spec_fields.dart';
import 'board.dart';
import '../domain/scoring.dart';
import '../detection/analysis.dart';
import '../detection/paper.dart';

part 'review/photo.dart';
part 'review/marks.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen(this.book, this.card, {super.key, this.step = 1, this.steps = 1, this.onNext});
  final VoidCallback? onNext;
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
    selectedBull = null;
    reset++;
    save();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> finish({bool another = false}) async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = true);
    await protect(context, () async {
      await book.flush();
      if (c.dirty || c.active == null) await book.confirmCard(c, generation: c.generation);
      if (mounted && another) widget.onNext?.call();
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
      if (c.revisions.isNotEmpty || c.attempts.isNotEmpty || c.printChecks.isNotEmpty)
        ('versions', 'Pogingen en resultaten', Icons.history),
      if (!c.filed && w.photo != null) ('uncertain', 'Foto onbeslist laten', Icons.help_outline),
      if (!c.filed && w.photo != null)
        ('blocked', 'Foto niet scorebaar', Icons.hide_image_outlined),
      if (w.photo != null &&
          !c.filed &&
          !w.manual &&
          w.marks.isEmpty &&
          c.active == null &&
          w.entries.isEmpty &&
          w.total.isEmpty &&
          !w.unresolved)
        ('archive', 'Alleen foto bewaren', Icons.photo_library_outlined),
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
      case 'archive':
        await filePhoto();
      case 'delete':
        await destroy();
    }
  }

  Future<void> destroy() async {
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

  Future<bool> resetProfile() async {
    if (!w.aligned && w.photo != null && w.anchor == null) {
      remember();
      return true;
    }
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

  void refreshEditor() {
    if (mounted) setState(() => reset++);
  }

  EntryMode get mode => !w.manual
      ? EntryMode.diagram
      : w.perPoint
      ? EntryMode.individual
      : EntryMode.total;
  void selectMode(EntryMode value) {
    if (mode == value || busy || c.filed) return;
    FocusManager.instance.primaryFocus?.unfocus();
    remember();
    w.manual = value != EntryMode.diagram;
    w.perPoint = value == EntryMode.individual;
    if (w.manual) {
      if (w.photo != null &&
          w.status == PhotoState.waiting &&
          w.marks.isEmpty &&
          w.anchor == null &&
          w.trial == null) {
        w.status = PhotoState.attachment;
      }
    } else {
      if (w.status == PhotoState.attachment) w.status = PhotoState.waiting;
      if (w.photo == null && !w.spec.measurable) {
        w.spec.rule = book.defaultDiagram(book.data.visits[c.visit]!);
      }
    }
    reset++;
    save();
  }

  Future<void> changeRule() async {
    final next = await chooseRule(context, book);
    if (!mounted || next == null || next.version == w.spec.rule.version) return;
    if (!await resetProfile() || !mounted) return;
    w.spec.rule = next;
    if (w.photo == null && !next.supported && !w.manual) {
      w.manual = true;
      w.perPoint = true;
    }
    reset++;
    save();
  }

  Future<void> keepPoints() async {
    if (busy) return;
    setState(() => busy = true);
    await protect(context, () async {
      await book.savePositions(c);
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => busy = false);
  }

  Widget footer({required bool ready, required bool raw}) {
    final next = widget.step < widget.steps;
    final pending = w.manual ? null : w.pending.firstOrNull;
    final canScan = raw && displayedRule.supported && book.photoAnalysisEnabled && !c.inspecting;
    String label;
    VoidCallback? tap;
    if (c.filed) {
      label = 'Opnieuw controleren';
      tap = () => protect(context, filePhoto);
    } else if (c.job != null) {
      label = 'Later verder';
      tap = later;
    } else if (pending != null) {
      label = 'Controleer punt ${w.marks.indexOf(pending) + 1}';
      tap = () => inspect(pending);
    } else if (raw && w.accepted.isNotEmpty && !w.unresolved && c.active == null) {
      label = 'Punten bewaren';
      tap = keepPoints;
    } else if (canScan && w.marks.isEmpty) {
      label = 'Foto analyseren';
      tap = () => protect(context, scan);
    } else if (raw &&
        w.marks.isEmpty &&
        !w.unresolved &&
        c.active == null &&
        w.entries.isEmpty &&
        w.total.isEmpty) {
      label = 'Alleen foto bewaren';
      tap = () => protect(context, filePhoto);
    } else if (!w.manual && !ready && (w.unresolved || raw || w.status == PhotoState.blocked)) {
      label = 'Later verder';
      tap = later;
    } else {
      label = next ? 'Bevestigen & volgende' : 'Bevestigen';
      if (ready || w.manual && (w.perPoint ? w.pointResult != null : w.total.isNotEmpty)) {
        tap = finish;
      }
    }
    final showNext = widget.onNext != null && !next && label == 'Bevestigen' && w.photo == null;
    final compact =
        MediaQuery.textScalerOf(context).scale(16) > 20 || MediaQuery.sizeOf(context).width < 340;
    return ActionBar(
      child: Row(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: busy ? null : tap,
              child: Text(label, textAlign: TextAlign.center),
            ),
          ),
          if (showNext) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Bevestigen en volgende kaart',
              child: compact
                  ? IconButton.filledTonal(
                      onPressed: busy || tap == null ? null : () => finish(another: true),
                      icon: const Icon(Icons.add),
                    )
                  : FilledButton.tonalIcon(
                      onPressed: busy || tap == null ? null : () => finish(another: true),
                      icon: const Icon(Icons.add),
                      label: const Text('Volgende'),
                    ),
            ),
          ],
          if (next && label != 'Later verder')
            IconButton(
              tooltip: 'Overslaan',
              onPressed: busy ? null : later,
              icon: const Icon(Icons.skip_next_rounded),
            ),
        ],
      ),
    );
  }

  Widget readout(Outcome? value, bool raw, bool ready) {
    final count = w.accepted.fold<int>(0, (n, m) => n + m.count);
    final caption = w.pending.isNotEmpty
        ? '$count geteld · ${w.pending.length} te controleren'
        : raw
        ? count == 0
              ? 'Tik op de foto om te markeren'
              : '${plural(count, 'punt', 'punten')} · zonder schaal'
        : w.status == PhotoState.blocked
        ? 'Foto niet scorebaar'
        : count == 0
        ? 'Tik op de kaart'
        : [
            plural(count, 'schot', 'schoten'),
            if (value != null) ready ? 'Indicatief · ${w.spec.scoringLabel}' : 'Tussenstand',
          ].join(' · ');
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (value != null) ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('$value', style: scoreStyle.copyWith(fontSize: 26)),
          ),
        ],
        Text(caption, style: Theme.of(context).textTheme.bodyMedium),
        if (!raw && !w.spec.rule.isBr && !c.filed && w.status != PhotoState.blocked)
          TextButton(onPressed: miss, child: const Text('+ Misser')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (ctx, _) {
      final visit = book.data.visits[c.visit];
      if (visit == null || book.data.cards[c.id] != c) return const SizedBox.shrink();
      final list = book.forVisit(c.visit);
      final photo = w.photo != null;
      final raw = photo && !w.manual && !w.aligned;
      final editable = !c.filed && c.job == null && !busy;
      final ready = !w.manual && calculateScore(w) != null && boundaries(w).isEmpty;
      final title = widget.steps > 1
          ? 'Controle ${widget.step} van ${widget.steps}'
          : 'Kaart ${list.indexOf(c) + 1}';
      final type = w.spec.rule.known
          ? w.spec.rule.name
          : !w.manual && photo
          ? 'Ringen · ${displayedRule.name}'
          : 'Kaarttype';
      final insets = MediaQuery.viewInsetsOf(context).bottom;
      final keyboard = insets > 0 && MediaQuery.sizeOf(context).height - insets > 240;
      return Scaffold(
        resizeToAvoidBottomInset: !keyboard,
        appBar: AppBar(
          titleSpacing: 0,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
          ),
          actions: [
            if (!c.filed) ...[
              IconButton(
                tooltip: 'Ongedaan maken',
                onPressed: !editable || undo.isEmpty ? null : rollback,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                tooltip: photo ? 'Foto aanpassen' : 'Foto toevoegen',
                onPressed: editable ? () => protect(context, photoTools) : null,
                icon: Icon(photo ? Icons.edit_outlined : Icons.add_a_photo_outlined),
              ),
            ],
            IconButton(
              tooltip: 'Kaart beheren',
              onPressed: busy ? null : () => protect(context, actions),
              icon: const Icon(Icons.more_vert),
            ),
          ],
        ),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(bottom: keyboard ? insets : 0),
          child: footer(ready: ready, raw: raw),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: SingleChildScrollView(
            controller: scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!c.filed) EntryPicker(mode, selectMode, photo: photo),
                if (book.error != null) SaveStatus(book),
                if (!w.manual) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: editable ? () => protect(context, changeRule) : null,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(child: Text(type)),
                                if (editable) const Icon(Icons.expand_more, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (w.spec.meters != null) Text('${formatNumber(w.spec.meters!)} m'),
                    ],
                  ),
                  AbsorbPointer(
                    absorbing: busy || c.filed,
                    child: photoArea(
                      live:
                          c.job == null &&
                          (!c.filed || w.marks.isNotEmpty) &&
                          (photo || w.spec.measurable),
                    ),
                  ),
                  if (c.job == null && (!c.filed || w.marks.isNotEmpty)) ...[
                    smallGap,
                    readout(calculateScore(w, complete: false), raw, ready),
                  ],
                  if (photo && !c.filed)
                    photoOptions(live: !raw && w.spec.measurable && w.status != PhotoState.blocked),
                  if (!raw && w.spec.rule.isBr) bullGrid(),
                ] else ...[
                  gap,
                  if (photo && w.perPoint) ...[
                    Semantics(
                      button: true,
                      label: 'Foto vergroten',
                      child: GestureDetector(
                        onTap: () => protect(context, previewPhoto),
                        child: Stack(
                          children: [
                            SizedBox(
                              height: (MediaQuery.sizeOf(context).height * .21)
                                  .clamp(100, 185)
                                  .toDouble(),
                              width: double.infinity,
                              child: IgnorePointer(child: photoArea(live: false)),
                            ),
                            const Positioned(
                              right: 8,
                              bottom: 8,
                              child: CircleAvatar(
                                radius: 18,
                                backgroundColor: ink,
                                child: Icon(Icons.fullscreen, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    smallGap,
                  ],
                  if (w.perPoint)
                    ValuePad(w, (change) {
                      remember();
                      change();
                      save();
                    }, key: ValueKey('values$reset'))
                  else
                    TotalForm(w, save, key: ValueKey('total$reset-${w.spec.rule.version}')),
                  if (photo && (!w.perPoint || w.unresolved)) ...[
                    smallGap,
                    if (w.unresolved)
                      const Notice('Deze score staat los van de nog open fotocontrole.'),
                    if (!w.perPoint) photoArea(live: false),
                  ],
                ],
                if (!w.manual && w.marks.isNotEmpty) ...[
                  if (!c.filed)
                    ExpansionTile(
                      title: const Text('Punten nakijken'),
                      tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                      children: markList(),
                    ),
                  GroupPanel(w),
                ],
                if (!c.filed)
                  ExpansionTile(
                    key: ValueKey('options$reset'),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                    childrenPadding: const EdgeInsets.only(top: 6, bottom: 12),
                    title: const Text('Kaartgegevens en notitie'),
                    children: [
                      SpecFields(book, w.spec, () {
                        if (w.photo == null && !w.spec.measurable && !w.manual) {
                          w.manual = true;
                          w.perPoint = true;
                        }
                        save();
                      }, onReset: resetProfile),
                      gap,
                      Field('Notitie bij kaart', w.note, (v) {
                        w.note = v;
                        save();
                      }, lines: 2),
                    ],
                  ),
                if (c.active != null && c.dirty)
                  TextButton.icon(
                    onPressed: () async {
                      if (await confirm(
                            context,
                            'Wijzigingen annuleren?',
                            'Je keert terug naar het bevestigde resultaat.',
                            'Terugzetten',
                          ) &&
                          mounted) {
                        c.discard();
                        undo.clear();
                        await book.save(c, edited: false);
                        refreshEditor();
                      }
                    },
                    icon: const Icon(Icons.restore),
                    label: const Text('Vorige score herstellen'),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
