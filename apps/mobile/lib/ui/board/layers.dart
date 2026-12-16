part of '../board.dart';

class _Layers extends StatefulWidget {
  const _Layers(this.board);
  final BoardState board;
  @override
  State<_Layers> createState() => _LayersState();
}

class _LayersState extends State<_Layers> {
  BoardState get board => widget.board;

  void change(VoidCallback apply) {
    if (!board.mounted) return;
    board._configure(apply);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final photo = board.widget.file != null;
    final rule = board.w.spec.rule;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          Row(
            children: [
              const Expanded(child: Text('Kaartweergave', style: heading)),
              IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: 'Sluiten',
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          smallGap,
          const Text('Puntgrootte'),
          smallGap,
          Row(
            children: [
              for (final s in _DotSize.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: board._dot == s ? colors.primaryContainer : null,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        side: BorderSide(
                          color: board._dot == s ? colors.primary : colors.outlineVariant,
                        ),
                      ),
                      onPressed: () {
                        change(() {
                          board._dot = s;
                          board.markers = true;
                        });
                        board._saveSize(s);
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.circle, size: s.radius * 2),
                          const SizedBox(width: 5),
                          Text(s.key),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          smallGap,
          Text(
            'Alleen de weergave verandert. De score blijft gelijk.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (photo) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: board.markers,
              title: const Text('Markeringen'),
              onChanged: (v) => change(() {
                board.markers = v;
                board.tool = Tool.inspect;
              }),
            ),
          ],
          if (photo && board.w.anchor != null && rule.target != null) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: board.lines,
              title: const Text('Ringlijnen'),
              onChanged: (v) => change(() => board.lines = v),
            ),
            if (board.lines && !rule.isBr) ...[
              const Text('Toon ringen vanaf'),
              smallGap,
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final zone in rule.target!.rings.reversed)
                    ChoiceChip(
                      showCheckmark: false,
                      selected: (board.outerValue ?? rule.target!.rings.last.value) == zone.value,
                      onSelected: (_) => change(() => board.outerValue = zone.value),
                      label: Text(zone == rule.target!.rings.last ? 'Alle' : '${zone.value}'),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
