part of '../review.dart';

extension _PhotoReview on _ReviewScreenState {
  Future<void> previewPhoto() async {
    final file = await PhotoStore(book).prepare(w.photo!, turns: w.turns);
    if (!mounted) return;
    await showPage<void>(
      context,
      Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('Foto bekijken')),
        body: Center(
          child: InteractiveViewer(maxScale: 18, child: Image.file(file, cacheWidth: 1800)),
        ),
      ),
    );
  }

  Future<void> scan() async {
    if (c.job != null || c.inspecting || c.filed) return;
    if (!await applyPhotoType() || !mounted) return;
    if (!book.photoAnalysisEnabled || !mounted) return;
    if (w.marks.isNotEmpty &&
        !await confirm(
          context,
          'Nieuwe analyse starten?',
          'Een geslaagde poging vervangt de huidige markeringen. Vorige beoordelingen blijven in de historie.',
          'Opnieuw analyseren',
        )) {
      return;
    }
    if (!mounted) return;
    remember();
    await ProcessingQueue.of(book).schedule(c);
  }

  Future<void> rotate(int direction) async {
    if (w.photo == null || c.job != null || c.inspecting) return;
    if ((w.marks.isNotEmpty || w.anchor != null) &&
        !await confirm(
          context,
          'Foto draaien?',
          'De huidige uitlijning en posities worden losgekoppeld. Eerdere pogingen, resultaten en het origineel blijven behouden.',
          'Draaien',
        )) {
      return;
    }
    if (!mounted) return;
    remember();
    selectedBull = null;
    w.rotate(direction);
    save();
    if (c.paperInfo == null) await ProcessingQueue.of(book).intake(c);
  }

  Future<void> filePhoto() async {
    if (busy) return;
    final closing = !c.filed;
    await book.filePhoto(c, filed: closing);
    if (mounted && closing) {
      message(context, 'Alleen als foto bewaard. Je kunt later een score toevoegen in Historiek.');
      Navigator.pop(context, true);
    }
  }

  Future<void> align({bool partial = false}) async {
    if (!await applyPhotoType() || !mounted) return;
    final file = await PhotoStore(book).prepare(w.photo!, turns: w.turns);
    if (!mounted) return;
    final value = await showPage<Json>(
      context,
      partial
          ? PartialAlignmentScreen(
              file,
              w,
              analysisEnabled: book.photoAnalysisEnabled && w.spec.rule.key == 'precision',
            )
          : AlignmentScreen(file, w),
    );
    if (value == null || !mounted) return;
    final updated = w.copy();
    alignWork(updated, value);
    remember();
    c.work = updated;
    save();
  }

  Rule get displayedRule {
    if (w.spec.rule.known) return w.spec.rule;
    if (w.photo != null && book.photoAnalysisEnabled) {
      return suggestion(c) ?? book.defaultDiagram(book.data.visits[c.visit]!);
    }
    return book.defaultDiagram(book.data.visits[c.visit]!);
  }

  Future<bool> applyPhotoType() async {
    final candidate = displayedRule;
    if (!candidate.supported) {
      message(context, 'Kies een gedrukte kaart met ringen of gebruik Per punt.');
      return false;
    }
    if (!w.spec.rule.known) {
      // A suggestion becomes part of the draft only when the user explicitly
      // starts an action for the displayed type. Imports alone never score.
      remember();
      w.spec.rule = candidate;
      save();
    }
    return true;
  }

  Future<void> changePhoto(bool camera, {bool reference = false}) async {
    final previous = w.copy();
    await selectPhotos(
      context,
      book,
      book.data.visits[c.visit]!,
      camera: camera,
      sheet: c,
      reference: reference,
      queued: reference ? null : ProcessingQueue.of(book).intake,
      after: () {
        if (!mounted) return;
        if (!reference && w.photo != previous.photo) {
          if (undo.length == 30) undo.removeAt(0);
          undo.add(previous);
          selectedBull = null;
        }
        refreshEditor();
      },
    );
  }

  Future<void> photoTools() async {
    final choice = await menu<String>(context, 'Foto', [
      if (w.photo != null) ...[
        ('right', 'Rechts draaien', Icons.rotate_right),
        ('left', 'Links draaien', Icons.rotate_left),
      ],
      (
        'camera',
        w.photo == null ? 'Foto maken' : 'Opnieuw fotograferen',
        Icons.photo_camera_outlined,
      ),
      ('gallery', w.photo == null ? 'Foto kiezen' : 'Foto vervangen', Icons.photo_library_outlined),
      if (w.photo != null) ('remove', 'Foto loskoppelen', Icons.link_off),
      if (c.photos.isNotEmpty)
        ('album', 'Alle foto’s (${c.photos.length})', Icons.collections_outlined),
      ('ref', 'Referentiefoto kiezen', Icons.add_photo_alternate_outlined),
    ]);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'left':
        await rotate(-1);
      case 'right':
        await rotate(1);
      case 'camera':
        await changePhoto(true);
      case 'gallery':
        await changePhoto(false);
      case 'ref':
        await changePhoto(false, reference: true);
      case 'remove':
        await removeImage(w.photo!);
      case 'album':
        await album();
    }
  }

  Future<void> removeImage(String hash) async {
    final archived =
        c.attempts.any((a) => a.photo == hash) ||
        c.revisions.any((r) => r.work.photo == hash || r.work.reference == hash);
    if (!await confirm(
          context,
          'Foto loskoppelen?',
          [
            if (w.photo == hash && w.marks.isNotEmpty)
              'De markeringen op deze werkfoto worden gewist.',
            if (archived)
              'De foto blijft in de geschiedenis om eerdere beoordelingen te kunnen openen.'
            else
              'Dit kan de enige kopie zijn. Een eventuele galerijfoto blijft staan.',
            'Bevestigde scores blijven bewaard.',
          ].join(' '),
          'Loskoppelen',
          danger: true,
        ) ||
        !mounted) {
      return;
    }
    await book.removePhoto(c, hash);
    undo.clear();
    selectedBull = null;
    if (mounted) refreshEditor();
  }

  Future<void> album() async {
    final choice = await showModalBottomSheet<(String, bool)>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: pad,
          children: [
            const Text('Foto’s op deze kaart', style: heading),
            gap,
            for (final hash in c.photos)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Thumbnail(book, hash, size: 50, turns: hash == w.photo ? w.turns : 0),
                title: Text(
                  hash == w.photo
                      ? 'Scorefoto'
                      : hash == w.reference
                      ? 'Referentiefoto'
                      : 'Eerdere foto',
                ),
                onTap: () => Navigator.pop(ctx, (hash, false)),
                trailing:
                    (hash == w.photo ||
                        hash == w.reference ||
                        !(c.attempts.any((a) => a.photo == hash) ||
                            c.revisions.any(
                              (r) => r.work.photo == hash || r.work.reference == hash,
                            )))
                    ? IconButton(
                        tooltip: 'Foto loskoppelen',
                        icon: const Icon(Icons.link_off),
                        onPressed: () => Navigator.pop(ctx, (hash, true)),
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final hash = choice.$1;
    if (choice.$2) {
      await removeImage(hash);
      return;
    }
    final file = await PhotoStore(book).prepare(hash, turns: hash == w.photo ? w.turns : 0);
    if (!mounted) return;
    final make = await showPage<bool>(
      context,
      Scaffold(
        appBar: AppBar(title: const Text('Foto bekijken')),
        body: Center(
          child: InteractiveViewer(maxScale: 15, child: Image.file(file, cacheWidth: 1800)),
        ),
        bottomNavigationBar: hash == w.photo
            ? null
            : ActionBar(
                child: Builder(
                  builder: (ctx) => FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Als scorefoto gebruiken'),
                  ),
                ),
              ),
      ),
    );
    if (make != true || !mounted || !await resetProfile() || !mounted) return;
    w.setPhoto(hash);
    save();
    if (c.paperInfo == null) await ProcessingQueue.of(book).intake(c);
  }

  Widget photoArea({required bool live}) {
    final key = '${w.photo}.${w.turns}';
    if (fileKey != key) {
      fileKey = key;
      image = w.photo == null ? null : PhotoStore(book).prepare(w.photo!, turns: w.turns);
    }
    if (w.photo == null) {
      return live ? Board(w, null, edit, inspect, key: board, book: book) : const SizedBox.shrink();
    }
    return FutureBuilder<File>(
      key: ValueKey(key),
      future: image,
      builder: (ctx, snap) {
        if (!snap.hasData) {
          if (snap.hasError) {
            return const Notice(
              'Foto niet leesbaar. Vervang ze of registreer de score.',
              warn: true,
            );
          }
          return SizedBox(
            height: 186,
            child: Center(child: Thumbnail(book, w.photo, size: 162, turns: w.turns)),
          );
        }
        if (live) return Board(w, snap.data, edit, inspect, key: board, book: book);
        return ClipRRect(
          borderRadius: cardRadius,
          child: ColoredBox(
            color: Theme.of(ctx).colorScheme.surface,
            child: SizedBox(
              height: (MediaQuery.sizeOf(ctx).height * .33).clamp(150, 330).toDouble(),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 14,
                child: Image.file(
                  snap.data!,
                  cacheWidth: 1600,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Notice('Foto niet leesbaar.', warn: true),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget photoOptions({required bool live}) {
    final last = c.attempts
        .where(
          (t) =>
              t.photo == w.photo &&
              (t.evidence['turns'] ?? 0) == w.turns &&
              t.spec.rule.version == w.spec.rule.version,
        )
        .lastOrNull;
    final issues = {
      ...photoWarnings(c),
      if (last != null && !w.partial && !w.aligned) ...last.issues,
    };
    final allowed = !c.inspecting && c.job == null && !busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.inspecting || c.job != null)
          Row(
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(c.inspecting ? 'Foto openen…' : 'Voorstellen zoeken…')),
              if (c.job != null)
                TextButton(
                  onPressed: () {
                    w.record('analyse onderbroken');
                    save();
                  },
                  child: const Text('Stoppen'),
                ),
            ],
          )
        else if (!live && !w.manual && !c.filed) ...[
          if (displayedRule.supported) ...[
            if (book.photoAnalysisEnabled && last?.failure != null && !w.aligned)
              Notice(
                displayedRule.isBr
                    ? 'De kaart past niet. Kies de papierhoeken of vul zelf de waarden in.'
                    : 'Geen volledige kaart gevonden. Gebruik Deelfoto of kies de vier hoeken.',
                warn: true,
              ),
            if (book.photoAnalysisEnabled && !w.spec.rule.known && suggestion(c) != null)
              Text(
                'Voorgesteld op basis van de opdruk.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                if (!displayedRule.isBr)
                  TextButton.icon(
                    onPressed: allowed ? () => protect(context, () => align(partial: true)) : null,
                    icon: const Icon(Icons.crop),
                    label: const Text('Deelfoto'),
                  ),
                TextButton.icon(
                  onPressed: allowed ? () => protect(context, align) : null,
                  icon: const Icon(Icons.crop_free),
                  label: const Text('Vier hoeken'),
                ),
              ],
            ),
          ],
        ],
        if (w.partial && live) ...[
          Text(
            'Deelfoto · alleen zichtbare markeringen',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (book.photoAnalysisEnabled &&
              last?.anchor?['method'] == 'cirkel' &&
              last?.failure != null)
            Text(last!.failure!),
        ],
        if (book.photoAnalysisEnabled &&
            issues.isNotEmpty &&
            !live &&
            !c.filed &&
            !w.manual &&
            last?.failure == null)
          Text(
            issues.join(' · '),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (live)
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              if (book.photoAnalysisEnabled && supportsProposals(w))
                TextButton.icon(
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: Text(w.partial ? 'Zoek in middenvlak' : 'Opnieuw analyseren'),
                  onPressed: allowed ? () => protect(context, scan) : null,
                ),
              TextButton.icon(
                icon: const Icon(Icons.crop_free),
                label: const Text('Uitlijnen'),
                onPressed: allowed
                    ? () => protect(context, () async {
                        final type = await menu(context, 'Uitlijnen', [
                          ('full', 'Vier hoeken', Icons.crop_free),
                          if (!w.spec.rule.isBr) ('partial', 'Deelfoto', Icons.crop),
                        ]);
                        if (type != null && mounted) await align(partial: type == 'partial');
                      })
                    : null,
              ),
            ],
          ),
      ],
    );
  }
}
