import 'package:flutter/services.dart';

import '../common.dart';

enum EntryMode { diagram, individual, total }

class EntryPicker extends StatelessWidget {
  const EntryPicker(this.mode, this.select, {super.key, required this.photo});
  final EntryMode mode;
  final ValueChanged<EntryMode> select;
  final bool photo;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final m in EntryMode.values)
              Expanded(
                child: Semantics(
                  selected: mode == m,
                  child: TextButton(
                    onPressed: () => select(m),
                    style: TextButton.styleFrom(
                      backgroundColor: m == mode ? colors.primary : null,
                      foregroundColor: m == mode ? colors.onPrimary : colors.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(switch (m) {
                        EntryMode.diagram => photo ? 'Foto' : 'Kaart',
                        EntryMode.individual => 'Per punt',
                        EntryMode.total => 'Totaal',
                      }),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One tap per value. No text field, scrolling to a form or confirmation
/// between values. Each change is an independently recoverable draft.
class ValuePad extends StatefulWidget {
  const ValuePad(this.work, this.changed, {super.key});
  final Work work;
  final void Function(void Function()) changed;
  @override
  State<ValuePad> createState() => _ValuePadState();
}

class _ValuePadState extends State<ValuePad> {
  int? replace;
  Work get w => widget.work;
  @override
  void didUpdateWidget(ValuePad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (w != oldWidget.work) replace = null;
  }

  void input(String value) {
    final index = replace;
    widget.changed(() {
      if (index == null) {
        w.entries.add(value);
      } else {
        w.entries[index] = value;
      }
      replace = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final n = w.entries.length;
    final full = n >= (w.spec.rule.isBr ? 25 : 10000);
    final sum = w.entries.fold<int>(0, (s, e) => s + (int.tryParse(e) ?? 10));
    final xs = w.entries.where((e) => e == 'X').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          inset: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(n == 0 ? '–' : '$sum/${w.spec.rule.isBr ? 250 : n * 10}', style: scoreStyle),
                  Text(
                    w.spec.rule.isBr
                        ? '$n van 25 vakken'
                        : [plural(n, 'schot', 'schoten'), if (xs > 0) '$xs X'].join(' · '),
                  ),
                ],
              ),
              SizedBox(
                height: 58,
                child: n == 0
                    ? const Align(alignment: Alignment.centerLeft, child: Text('Tik je punten aan'))
                    : Row(
                        children: [
                          Expanded(
                            child: ListView.builder(
                              reverse: true,
                              scrollDirection: Axis.horizontal,
                              itemCount: n,
                              itemBuilder: (context, i) {
                                final j = n - 1 - i;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Center(
                                    child: ChoiceChip(
                                      showCheckmark: false,
                                      selected: replace == j,
                                      label: Text(w.entries[j]),
                                      tooltip: 'Waarde ${j + 1} aanpassen',
                                      onSelected: (on) => setState(() => replace = on ? j : null),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: 'Waarde wissen',
                            icon: const Icon(Icons.backspace_outlined),
                            onPressed: () => widget.changed(() {
                              w.entries.removeAt(replace ?? n - 1);
                              replace = null;
                            }),
                          ),
                        ],
                      ),
              ),
              if (replace != null) Text('Kies de nieuwe waarde voor nummer ${replace! + 1}.'),
            ],
          ),
        ),
        gap,
        for (final row in const [
          ['10', '9', '8', 'X'],
          ['7', '6', '5', '4'],
          ['3', '2', '1', '0'],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                for (final (i, value) in row.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      key: ValueKey('value-$value'),
                      onPressed: full && replace == null ? null : () => input(value),
                      style: FilledButton.styleFrom(
                        backgroundColor: value == 'X' || value == '10'
                            ? colors.primaryContainer
                            : colors.surface,
                        foregroundColor: colors.onSurface,
                        minimumSize: const Size(0, 60),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                      ),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(value)),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class TotalForm extends StatefulWidget {
  const TotalForm(this.work, this.onSave, {super.key});
  final Work work;
  final VoidCallback onSave;
  @override
  State<TotalForm> createState() => _TotalFormState();
}

class _TotalFormState extends State<TotalForm> {
  Work get w => widget.work;
  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(w.total);
    final limit = w.spec.rule.isBr
        ? 250
        : w.maximum.isEmpty
        ? w.inferredMaximum
        : int.tryParse(w.maximum);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          initialValue: w.total,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(8),
          ],
          textInputAction: TextInputAction.done,
          autofocus: w.total.isEmpty && w.photo == null,
          onChanged: (v) {
            w.total = v;
            widget.onSave();
          },
          style: scoreStyle,
          decoration: InputDecoration(
            labelText: 'Score',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            labelStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
            suffixText: limit == null ? null : '/ $limit',
            suffixStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            errorText: n != null && limit != null && n > limit
                ? 'Controleer de score of het maximum.'
                : null,
          ),
        ),
        if (n != null && limit != null && limit > 0 && n <= limit) ...[
          smallGap,
          Text(pct(100 * n / limit), style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
        smallGap,
        ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
          title: const Text('Scoredetails'),
          children: [
            if (!w.spec.rule.isBr) ...[
              Field(
                'Maximum',
                w.maximum,
                (v) {
                  w.maximum = v;
                  widget.onSave();
                },
                number: true,
                hint: w.inferredMaximum?.toString() ?? 'Optioneel',
              ),
              gap,
            ],
            Pair(
              Field('Aantal', w.count, (v) {
                w.count = v;
                widget.onSave();
              }, number: true),
              Field('X-count', w.x, (v) {
                w.x = v;
                widget.onSave();
              }, number: true),
              breakAt: 250,
            ),
            smallGap,
          ],
        ),
      ],
    );
  }
}
