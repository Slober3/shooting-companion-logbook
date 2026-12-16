part of '../review.dart';

extension _Marks on _ReviewScreenState {
  void edit(Mark m, bool add) {
    remember();
    final paper = book.data.photos[w.photo];
    if (paper != null) {
      w.photoAspect = w.turns.isOdd ? paper.height / paper.width : paper.width / paper.height;
    }
    if (add) {
      w.marks.add(m);
    } else {
      w.marks[w.marks.indexWhere((e) => e.id == m.id)] = m;
    }
    // The operator has supplied a new location. Drop the uncertainty from
    // the old proposal and apply the normal manual review threshold.
    m.uncertaintyMm = w.partial ? 1.0 : null;
    m.choice = Choice.proposed;
    if (boundaries(w).contains(m.id)) {
      m.choice = Choice.pending;
      m.reason = 'Scoregrens';
    } else {
      m.choice = Choice.checked;
      m.reason = '';
    }
    w.record(add ? 'toegevoegd' : 'verplaatst', m);
    w.refresh();
    save();
  }

  void miss([String? bull]) {
    remember();
    final m = Mark(miss: true, bull: bull);
    w.marks.add(m);
    w.record('misser', m);
    w.refresh();
    save();
  }

  Future<void> inspect(Mark m) async {
    final caption = m.caption(w.spec.rule, w.marks.indexOf(m));
    if (!m.miss) {
      if (w.photo != null && !w.aligned && m.sourceX != null && m.sourceY != null) {
        board.currentState?.focusPhoto(m.sourceX!, m.sourceY!, id: m.id, zoom: 8);
      } else {
        board.currentState?.focus(m.x, m.y, id: m.id, zoom: w.spec.rule.isBr ? 9 : 10);
      }
      if (scroll.hasClients && scroll.offset > 0) {
        await scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
        if (!mounted) return;
      }
    }
    final choice = await menu(context, '$caption${m.reason.isEmpty ? '' : ' · ${m.reason}'}', [
      ('no', m.source == 'OpenCV' ? 'Uitsluiten' : 'Verwijderen', Icons.delete_outline),
      if (!m.miss && m.reason != 'Proefroos') ...[
        if (m.choice != Choice.checked || m.count > 1)
          ('yes', 'Eén markering bevestigen', Icons.check_circle_outline),
        ('count', 'Meervoudig bevestigen', Icons.filter_2_outlined),
        ('move', 'Verplaatsen', Icons.open_with),
        ('doubt', 'Onbeslist laten', Icons.help_outline),
      ],
    ]);
    if (!mounted || choice == null || !w.marks.contains(m)) return;
    if (choice == 'move') {
      board.currentState?.relocate(m);
      scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      return;
    }
    int count = 1;
    if (choice == 'count') {
      final answer = await askText(
        context,
        'Aantal op deze positie',
        number: true,
        initial: m.count > 1 ? m.count.toString() : '',
        hint: 'Vul alleen een zeker aantal in. Kies anders Onbeslist.',
      );
      if (!mounted || answer == null) return;
      count = int.tryParse(answer) ?? 0;
      if (count < 2 || count > 1000) {
        message(context, 'Vul een geheel aantal van 2 t/m 1000 in.');
        return;
      }
    }
    if (w.aligned &&
        w.spec.rule.isBr &&
        (choice == 'yes' || choice == 'count') &&
        w.spec.rule.target!.bullAt(m.x, m.y, recordOnly: true) == null) {
      message(context, 'Controleer eerst de positie binnen een wedstrijdvak.');
      return;
    }
    remember();
    if (choice == 'no') {
      m.choice = Choice.excluded;
      if (m.source != 'OpenCV') w.marks.remove(m);
      w.record('verwijderd', m);
    } else if (choice == 'doubt') {
      m.choice = Choice.pending;
      m.reason = m.reason.isEmpty ? 'Onbeslist' : m.reason;
      w.record('onbeslist', m);
    } else {
      m.choice = Choice.checked;
      m.count = count;
      w.record('bevestigd', m);
    }
    w.refresh();
    save();
  }

  Widget bullGrid() {
    final empty = w.emptyBulls;
    final bulls = w.spec.rule.target!.recordBulls;
    final chosen = bulls.where((b) => b.id == selectedBull).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${25 - empty.length}/25 vakken ingevuld', style: heading),
        smallGap,
        const Text(
          'Laagste score per vak · geen strafpunten. Proefroosjes tellen niet mee.',
          style: TextStyle(fontSize: 14),
        ),
        smallGap,
        LayoutBuilder(
          builder: (ctx, box) => Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final b in bulls)
                Builder(
                  builder: (ctx) {
                    final list = w.marks.where(
                      (m) => m.bull == b.id && m.choice != Choice.excluded,
                    );
                    final flag = list.any((m) => m.choice == Choice.pending)
                        ? '?'
                        : empty.contains(b.id)
                        ? '○'
                        : list.fold(0, (n, m) => n + m.count) > 1
                        ? '×'
                        : '✓';
                    return SizedBox(
                      width: (box.maxWidth - 16) / 5,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: b.id == selectedBull
                              ? Theme.of(ctx).colorScheme.primaryContainer
                              : null,
                        ),
                        onPressed: () {
                          selectedBull = b.id;
                          refreshEditor();
                          board.currentState?.focus(b.centerXMm, b.centerYMm, zoom: 6);
                          scroll.animateTo(
                            0,
                            duration: const Duration(milliseconds: 230),
                            curve: Curves.easeOut,
                          );
                        },
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${b.label} $flag', textAlign: TextAlign.center),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const Text(
          '○ open    ✓ gekozen    ? twijfel    × meerdere',
          style: TextStyle(fontSize: 13),
        ),
        if (chosen != null) ...[
          smallGap,
          OutlinedButton.icon(
            onPressed: () => miss(chosen.id),
            icon: const Icon(Icons.remove_circle_outline),
            label: Text('Misser in vak ${chosen.label}'),
          ),
        ],
      ],
    );
  }

  List<Widget> markList() {
    final values = {for (final s in details(w)?.shots ?? const <ScoredImpact>[]) s.impact.id: s};
    return [
      for (final (i, m) in w.marks.indexed)
        if (m.reason != 'Proefroos')
          ListTile(
            key: ValueKey(m.id),
            contentPadding: EdgeInsets.zero,
            onTap: () => inspect(m),
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: m.choice == Choice.pending ? ochre : mint,
              foregroundColor: ink,
              child: Text(
                m.badge(w.spec.rule, i),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            title: Text(
              m.miss
                  ? 'Misser'
                  : switch (m.choice) {
                      Choice.pending => m.reason.isEmpty ? 'Twijfel' : m.reason,
                      Choice.excluded => 'Uitgesloten',
                      Choice.proposed => 'Voorstel',
                      Choice.checked => 'Nagekeken',
                    },
            ),
            subtitle: w.spec.rule.isBr ? Text(m.caption(w.spec.rule, i)) : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.accepted)
                  Text('${m.count > 1 ? '${m.count} × ' : ''}${values[m.id]?.value ?? '–'}'),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
    ];
  }
}
